"""BG/NBD and Gamma-Gamma models: who is still active, and how much revenue to expect.

Implements, with numpy and scipy, from the closed-form likelihoods of the papers:
  - BG/NBD (Fader, Hardie and Lee, 2005, "Counting Your Customers the Easy Way"):
    probability that a customer is still active, expected number of purchases;
  - Gamma-Gamma (Fader, Hardie and Lee, 2005, "RFM and CLV"): expected value per purchase.
Expected revenue = expected purchases x expected value per purchase.

Steps:
  1. Check the Gamma-Gamma assumption (purchase value independent of frequency).
  2. Fit both models on the calibration period, predict the 183-day holdout, compare with what happened.
  3. Fit on the full period and score every customer on 2011-12-09.

The December 2009 cohort is left-censored (its first observed purchase is not its first
purchase): it is excluded from the fits, and scored with the parameters of the other customers.

Usage (from the repository root, after src/run_sql.py):
    python src/bgnbd.py
"""
from pathlib import Path

import numpy as np
import pandas as pd
from scipy.optimize import minimize
from scipy.special import betaln, gammaln, hyp2f1

DB = "retail.duckdb"
HOLDOUT_DAYS = 183
SCORE_HORIZON_DAYS = 90
FIGURE = Path("reports/figures/fig5_bgnbd_holdout.png")


# ---------- model ----------

def neg_log_likelihood(log_params, x, t_x, T):
    r, alpha, a, b = np.exp(log_params)
    a1 = gammaln(r + x) - gammaln(r) + r * np.log(alpha)
    a2 = betaln(a, b + x) - betaln(a, b)
    a3 = -(r + x) * np.log(alpha + T)
    a4 = np.where(
        x > 0,
        np.log(a) - np.log(np.maximum(b + x - 1, 1e-12)) - (r + x) * np.log(alpha + t_x),
        -np.inf,
    )
    return -(a1 + a2 + np.logaddexp(a3, a4)).sum()


def _minimize(nll, args, n_params: int):
    """Several starting points and two methods; keeps the best fit.
    A single Nelder-Mead run can stop in a poor local solution (seen on the Gamma-Gamma fit)."""
    starts = [np.zeros(n_params), np.full(n_params, -1.0), np.full(n_params, 1.0), np.full(n_params, 3.0)]
    results = [minimize(nll, x0=s, args=args, method=m,
                        options={"maxiter": 20000} | ({"xatol": 1e-8, "fatol": 1e-8} if m == "Nelder-Mead" else {}))
               for s in starts for m in ("Nelder-Mead", "L-BFGS-B")]
    results = [r for r in results if np.isfinite(r.fun)]
    return min(results, key=lambda r: r.fun)


def fit(df: pd.DataFrame) -> dict:
    """df: frequency, recency, age (days). Returns the four parameters and the fit quality."""
    x, t_x, T = (df[c].to_numpy(dtype=float) for c in ("frequency", "recency", "age"))
    result = _minimize(neg_log_likelihood, (x, t_x, T), 4)
    r, alpha, a, b = np.exp(result.x)
    return {"r": r, "alpha": alpha, "a": a, "b": b,
            "log_likelihood": -result.fun, "customers": len(df)}


def _odds_dead(p, x, t_x, T):
    return np.where(x > 0, (p["a"] / (p["b"] + x - 1)) * ((p["alpha"] + T) / (p["alpha"] + t_x)) ** (p["r"] + x), 0.0)


def probability_alive(p: dict, df: pd.DataFrame) -> np.ndarray:
    x, t_x, T = (df[c].to_numpy(dtype=float) for c in ("frequency", "recency", "age"))
    return 1.0 / (1.0 + _odds_dead(p, x, t_x, T))


def expected_purchases(p: dict, df: pd.DataFrame, t: float) -> np.ndarray:
    """Expected number of purchases in the next t days."""
    x, t_x, T = (df[c].to_numpy(dtype=float) for c in ("frequency", "recency", "age"))
    r, alpha, a, b = p["r"], p["alpha"], p["a"], p["b"]
    hyp = hyp2f1(r + x, b + x, a + b + x - 1, t / (alpha + T + t))
    numerator = (a + b + x - 1) / (a - 1) * (1 - ((alpha + T) / (alpha + T + t)) ** (r + x) * hyp)
    return numerator / (1.0 + _odds_dead(p, x, t_x, T))


def gg_neg_log_likelihood(log_params, x, m):
    p, q, gamma = np.exp(log_params)
    return -(gammaln(p * x + q) - gammaln(p * x) - gammaln(q) + q * np.log(gamma)
             + (p * x - 1) * np.log(m) + p * x * np.log(x) - (p * x + q) * np.log(x * m + gamma)).sum()


def gg_fit(df: pd.DataFrame) -> dict:
    """Gamma-Gamma fit on repeat customers. df: frequency, monetary (average repeat purchase value)."""
    r = df[(df.frequency > 0) & (df.monetary > 0)]
    x, m = r.frequency.to_numpy(dtype=float), r.monetary.to_numpy(dtype=float)
    result = _minimize(gg_neg_log_likelihood, (x, m), 3)
    p, q, gamma = np.exp(result.x)
    if q <= 1:
        raise RuntimeError(f"Gamma-Gamma fit failed (q = {q:.3f}): {result.message}")
    return {"p": p, "q": q, "gamma": gamma, "log_likelihood": -result.fun, "customers": len(r)}


def expected_value(g: dict, df: pd.DataFrame) -> np.ndarray:
    """Expected value per purchase; population mean for customers with no repeat purchase."""
    x = df.frequency.to_numpy(dtype=float)
    m = df.monetary.fillna(0).to_numpy(dtype=float)
    population_mean = g["p"] * g["gamma"] / (g["q"] - 1)
    conditional = (g["gamma"] + m * x) * g["p"] / (g["p"] * x + g["q"] - 1)
    return np.where(x > 0, conditional, population_mean)


# ---------- validation ----------

def holdout_validation(cal: pd.DataFrame, p: dict) -> pd.DataFrame:
    """Average actual vs predicted holdout purchases, by number of repeat purchases in calibration."""
    d = cal.copy()
    d["predicted"] = expected_purchases(p, d, HOLDOUT_DAYS)
    d["group"] = d.frequency.clip(upper=7).astype(int)
    out = d.groupby("group").agg(customers=("customer_id", "size"),
                                 actual=("holdout_purchases", "mean"),
                                 predicted=("predicted", "mean")).reset_index()
    out["label"] = out.group.astype(str).where(out.group < 7, "7+")
    total = pd.DataFrame([{"group": -1, "label": "total", "customers": len(d),
                           "actual": d.holdout_purchases.sum(), "predicted": d.predicted.sum()}])
    return pd.concat([out, total], ignore_index=True)


def validation_figure(v: pd.DataFrame, path: Path) -> None:
    import matplotlib.pyplot as plt

    from make_figures import BLUE_DARK, BLUE_LIGHT, GRID, TEXT, TEXT_2  # same style as the other charts

    d = v[v.group >= 0]
    x = np.arange(len(d))
    w = 0.38
    fig, ax = plt.subplots(figsize=(9, 4.5))
    ax.bar(x - w / 2, d.actual, width=w - 0.04, color=BLUE_DARK, label="Actual")
    ax.bar(x + w / 2, d.predicted, width=w - 0.04, color=BLUE_LIGHT, label="Predicted by the model")
    for xi, v_ in zip(x - w / 2, d.actual):
        ax.text(xi, v_ + 0.05, f"{v_:.1f}", ha="center", fontsize=8, color=TEXT)
    for xi, v_ in zip(x + w / 2, d.predicted):
        ax.text(xi, v_ + 0.05, f"{v_:.1f}", ha="center", fontsize=8, color=TEXT_2)
    ax.set_xticks(x, d.label)
    ax.set_xlabel("Repeat purchases during calibration (up to 2011-06-09)")
    ax.set_ylabel("Purchases in the next 183 days\n(average per customer)")
    ax.grid(axis="y", color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)
    ax.legend(frameon=False, loc="upper left")
    tot = v[v.group == -1].iloc[0]
    ax.set_title(f"The model predicts {tot.predicted:,.0f} purchases in the test period; "
                 f"{tot.actual:,.0f} happened", loc="left", fontsize=11)
    fig.text(0.01, 0.01, f"{int(tot.customers):,} new customers acquired before 2011-06-09. "
             "Purchase = purchase day.", fontsize=8, color=TEXT_2)
    fig.tight_layout(rect=(0, 0.03, 1, 1))
    fig.savefig(path, dpi=150)
    plt.close(fig)


def gamma_gamma_check(day_values: pd.DataFrame) -> dict:
    """day_values: customer_id, purchase value per purchase day. Repeat customers only."""
    g = day_values.groupby("customer_id").value.agg(["size", "mean"])
    g = g[g["size"] > 1]
    return {"repeat_customers": len(g),
            "pearson_frequency_vs_avg_value": float(np.corrcoef(g["size"] - 1, g["mean"])[0, 1]),
            "spearman_frequency_vs_avg_value": float(pd.Series(g["size"]).corr(g["mean"], method="spearman"))}


# ---------- pipeline ----------

def main() -> None:
    import duckdb

    con = duckdb.connect(DB)
    data = con.execute("SELECT * FROM model_bgnbd_input").fetchdf()
    cal = data[(data.period == "calibration") & ~data.is_left_censored_cohort]
    full = data[data.period == "full"]

    # 1. Gamma-Gamma assumption
    gg_check = gamma_gamma_check(con.execute("""
        SELECT i.customer_id, CAST(i.invoice_date AS DATE) AS purchase_date, SUM(i.invoice_revenue) AS value
        FROM mart_invoices AS i
        JOIN mart_customers AS c USING (customer_id)
        WHERE NOT c.is_left_censored_cohort
        GROUP BY 1, 2
    """).fetchdf())

    # 2. Calibration fits and holdout test
    p_cal = fit(cal)
    g_cal = gg_fit(cal)
    validation = holdout_validation(cal, p_cal)
    validation_figure(validation, FIGURE)
    cal = cal.assign(predicted_purchases=expected_purchases(p_cal, cal, HOLDOUT_DAYS),
                     predicted_value=expected_value(g_cal, cal))
    cal = cal.assign(predicted_revenue=cal.predicted_purchases * cal.predicted_value)
    with_holdout = cal[(cal.holdout_purchases > 0) & (cal.frequency > 0)]
    holdout_checks = {
        "holdout_purchases_actual": cal.holdout_purchases.sum(),
        "holdout_purchases_predicted": cal.predicted_purchases.sum(),
        "spearman_predicted_vs_actual_purchases": cal.predicted_purchases.corr(cal.holdout_purchases, method="spearman"),
        "holdout_revenue_actual": cal.holdout_revenue.sum(),
        "holdout_revenue_predicted": cal.predicted_revenue.sum(),
        "spearman_predicted_vs_actual_revenue": cal.predicted_revenue.corr(cal.holdout_revenue, method="spearman"),
        "holdout_avg_value_actual_mean": (with_holdout.holdout_revenue / with_holdout.holdout_purchases).mean(),
        "holdout_avg_value_predicted_mean": with_holdout.predicted_value.mean(),
        "spearman_predicted_vs_actual_avg_value": with_holdout.predicted_value.corr(
            with_holdout.holdout_revenue / with_holdout.holdout_purchases, method="spearman"),
    }

    # 3. Full fits and scores on 2011-12-09
    fit_population = full[~full.is_left_censored_cohort]
    p_full = fit(fit_population)
    g_full = gg_fit(fit_population)
    scores = full[["customer_id", "is_left_censored_cohort", "frequency"]].copy()
    scores["p_alive"] = probability_alive(p_full, full)
    scores[f"expected_purchases_{SCORE_HORIZON_DAYS}d"] = expected_purchases(p_full, full, SCORE_HORIZON_DAYS)
    scores["expected_value_per_purchase"] = expected_value(g_full, full)
    scores[f"expected_revenue_{SCORE_HORIZON_DAYS}d"] = (
        scores[f"expected_purchases_{SCORE_HORIZON_DAYS}d"] * scores["expected_value_per_purchase"])

    params = pd.DataFrame([
        {"model": "bgnbd", "period": "calibration", **p_cal},
        {"model": "bgnbd", "period": "full", **p_full},
        {"model": "gamma_gamma", "period": "calibration", **g_cal},
        {"model": "gamma_gamma", "period": "full", **g_full},
    ])
    summary = pd.DataFrame([{"metric": k, "value": float(v)} for k, v in {**gg_check, **holdout_checks}.items()])
    for name, df in [("model_bgnbd_params", params), ("model_bgnbd_validation", validation),
                     ("model_bgnbd_scores", scores), ("model_bgnbd_summary", summary)]:
        con.register("tmp_df", df)
        con.execute(f"CREATE OR REPLACE TABLE {name} AS SELECT * FROM tmp_df")
        con.unregister("tmp_df")
    con.execute(Path("sql/model/02_bgnbd_segments.sql").read_text(encoding="utf-8"))

    pd.set_option("display.width", 160)
    print("Parameters:\n", params.round(4).to_string(index=False))
    print("\nHoldout test:\n", validation.round(2).to_string(index=False))
    print("\nChecks:\n", summary.round(3).to_string(index=False))
    print("\nAt-risk and cannot-lose customers:\n",
          con.execute("SELECT * FROM model_bgnbd_segments ORDER BY 1, 2").fetchdf().round(3).to_string(index=False))
    print(f"\nFigure written: {FIGURE}")
    con.close()


if __name__ == "__main__":
    main()
