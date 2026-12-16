"""Build the report figures from the DuckDB database.

Usage (from the repository root, after src/run_sql.py):
    python src/make_figures.py

Writes PNG files to reports/figures/.
"""
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
from matplotlib.colors import LinearSegmentedColormap

OUT = Path("reports/figures")

# Palette: one blue ramp for magnitude, two categorical slots for comparisons
BLUE_RAMP = ["#cce3fd", "#9dc8f7", "#6aabf1", "#338ced", "#2370cd", "#1757ac", "#0e3d7e"]
SERIES_1 = "#257de0"  # blue, single-series charts
BLUE_DARK = "#1757ac"   # paired bars: main measure
BLUE_LIGHT = "#84b9f3"  # paired bars: comparison measure
TEXT = "#191919"
TEXT_2 = "#666666"
GRID = "#e6e6e6"

plt.rcParams.update({
    "font.family": "DejaVu Sans",
    "font.size": 10,
    "axes.edgecolor": GRID,
    "axes.labelcolor": TEXT_2,
    "axes.titlecolor": TEXT,
    "xtick.color": TEXT_2,
    "ytick.color": TEXT_2,
    "axes.spines.top": False,
    "axes.spines.right": False,
    "figure.dpi": 150,
})

SEGMENT_LABELS = {
    "champions": "Champions",
    "loyal": "Loyal",
    "regulars_slipping": "Regulars slipping",
    "potential_loyalists": "Potential loyalists",
    "hibernating": "Hibernating",
    "cannot_lose": "Cannot lose",
    "need_attention": "Need attention",
    "about_to_sleep": "About to sleep",
    "promising": "Promising",
    "new_customers": "New customers",
}


def cohort_heatmap(ret: pd.DataFrame, path: Path) -> None:
    """ret: cohort_month, months_since_first, retention_rate (Dec 2009 cohort already removed)."""
    data = ret[(ret.months_since_first >= 1) & (ret.months_since_first <= 12)].copy()
    data["cohort"] = pd.to_datetime(data.cohort_month.astype(str)).dt.strftime("%Y-%m")
    grid = data.pivot(index="cohort", columns="months_since_first", values="retention_rate")
    grid = grid.reindex(columns=range(1, 13))

    fig, ax = plt.subplots(figsize=(9, 8))
    cmap = LinearSegmentedColormap.from_list("blue", BLUE_RAMP)
    cmap.set_bad("#ffffff")
    ax.imshow(np.ma.masked_invalid(grid.values), cmap=cmap, vmin=0, vmax=0.35, aspect="auto")
    for i in range(grid.shape[0]):
        for j in range(grid.shape[1]):
            v = grid.values[i, j]
            if np.isfinite(v):
                ax.text(j, i, f"{v:.0%}", ha="center", va="center", fontsize=7,
                        color="#ffffff" if v >= 0.22 else TEXT)
    ax.set_xticks(range(12), [f"M+{k}" for k in range(1, 13)])
    ax.set_yticks(range(grid.shape[0]), grid.index)
    ax.tick_params(length=0)
    for side in ax.spines.values():
        side.set_visible(False)
    ax.set_xlabel("Months after first purchase")
    ax.set_ylabel("Cohort (month of first purchase)")
    ax.set_title("Share of each cohort buying in a given month after acquisition",
                 loc="left", fontsize=11)
    fig.text(0.01, 0.01, "December 2009 cohort excluded (left-censored). Blank cells: not yet observable "
             "(activity counted up to November 2011).", fontsize=8, color=TEXT_2)
    fig.tight_layout(rect=(0, 0.03, 1, 1))
    fig.savefig(path)
    plt.close(fig)


def gap_histogram(gaps: pd.Series, at_risk: float, lapsed: float, path: Path) -> None:
    """gaps: days between two purchase days of the same customer."""
    cap = 400
    clipped = gaps.clip(upper=cap)
    fig, ax = plt.subplots(figsize=(9, 4.5))
    bins = np.arange(0, cap + 10, 10)
    ax.hist(clipped, bins=bins, color=SERIES_1, edgecolor="#ffffff", linewidth=1)
    ax.grid(axis="y", color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)
    top = ax.get_ylim()[1]
    for x, label, side in [(at_risk, f"At risk after {at_risk:.0f} days\n(80th percentile)", "right"),
                           (lapsed, f"Lapsed after {lapsed:.0f} days\n(90th percentile)", "left")]:
        ax.axvline(x, color=TEXT, linewidth=1.2, linestyle="--")
        offset = -5 if side == "right" else 5
        ax.text(x + offset, top * 0.92, label, fontsize=9, color=TEXT, va="top", ha=side)
    ax.set_xlim(0, cap + 10)
    ax.set_xticks(list(range(0, cap, 50)) + [cap], [str(t) for t in range(0, cap, 50)] + [f"{cap}+"])
    ax.set_xlabel("Days between two purchase days of the same customer")
    ax.set_ylabel("Number of gaps")
    ax.set_title(f"Half of repeat purchases happen within {gaps.median():.0f} days",
                 loc="left", fontsize=11)
    fig.text(0.01, 0.01, f"{len(gaps):,} gaps. Gaps above {cap} days grouped in the last bar.",
             fontsize=8, color=TEXT_2)
    fig.tight_layout(rect=(0, 0.03, 1, 1))
    fig.savefig(path)
    plt.close(fig)


def segment_bars(seg: pd.DataFrame, path: Path) -> None:
    """seg: rfm_segment, customers, net_revenue."""
    d = seg.copy()
    d["pct_customers"] = d.customers / d.customers.sum()
    d["pct_revenue"] = d.net_revenue / d.net_revenue.sum()
    d = d.sort_values("pct_revenue")
    y = np.arange(len(d))
    h = 0.38
    fig, ax = plt.subplots(figsize=(9, 6))
    ax.barh(y + h / 2, d.pct_revenue, height=h - 0.04, color=BLUE_DARK, label="Share of net revenue")
    ax.barh(y - h / 2, d.pct_customers, height=h - 0.04, color=BLUE_LIGHT, label="Share of customers")
    for yi, v in zip(y + h / 2, d.pct_revenue):
        ax.text(v + 0.005, yi, f"{v:.1%}", va="center", fontsize=8, color=TEXT)
    for yi, v in zip(y - h / 2, d.pct_customers):
        ax.text(v + 0.005, yi, f"{v:.1%}", va="center", fontsize=8, color=TEXT_2)
    ax.set_yticks(y, [SEGMENT_LABELS.get(s, s) for s in d.rfm_segment])
    ax.tick_params(axis="y", length=0)
    ax.set_xlim(0, max(d.pct_revenue.max(), d.pct_customers.max()) * 1.15)
    ax.xaxis.set_major_formatter(matplotlib.ticker.PercentFormatter(1.0, decimals=0))
    ax.grid(axis="x", color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)
    ax.legend(loc="lower right", frameon=False)
    top = d[d.rfm_segment.isin(["champions", "loyal"])]
    ax.set_title(f"Champions and loyal customers: {top.pct_customers.sum():.0%} of customers, "
                 f"{top.pct_revenue.sum():.0%} of net revenue", loc="left", fontsize=11)
    fig.text(0.01, 0.01, f"All {d.customers.sum():,} customers. Segments from recency and frequency scores.",
             fontsize=8, color=TEXT_2)
    fig.tight_layout(rect=(0, 0.03, 1, 1))
    fig.savefig(path)
    plt.close(fig)


def second_purchase_curve(curve: pd.DataFrame, at_risk: float, path: Path) -> None:
    """curve: day, share_returned, customers_observed."""
    c = curve.sort_values("day")
    n = int(c.customers_observed.iloc[0])
    share = c.set_index("day").share_returned
    fig, ax = plt.subplots(figsize=(9, 4.5))
    ax.plot(c.day, c.share_returned, color=SERIES_1, linewidth=2)
    ax.axvline(at_risk, color=TEXT, linewidth=1.2, linestyle="--")
    ax.text(at_risk + 5, 0.05, f"At-risk threshold\n({at_risk:.0f} days)", fontsize=9, color=TEXT)
    for day in (60, 365):
        v = share.loc[day]
        ax.plot([day], [v], marker="o", markersize=8, color=SERIES_1,
                markeredgecolor="#ffffff", markeredgewidth=2)
        ax.text(day - 6, v + 0.04, f"Day {day}: {v:.0%}", fontsize=9, color=TEXT, ha="right")
    ax.set_xlim(0, 370)
    ax.set_ylim(0, 0.8)
    ax.set_xticks([0, 30, 60, 90, 120, 180, 240, 300, 365])
    ax.yaxis.set_major_formatter(matplotlib.ticker.PercentFormatter(1.0, decimals=0))
    ax.grid(axis="y", color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)
    ax.set_xlabel("Days since first purchase")
    ax.set_ylabel("New customers who came back")
    ax.set_title(f"{share.loc[60]:.0%} of new customers are back within 60 days; the pace then slows",
                 loc="left", fontsize=11)
    fig.text(0.01, 0.01, f"{n:,} new customers observed for at least 365 days "
             "(December 2009 cohort excluded).", fontsize=8, color=TEXT_2)
    fig.tight_layout(rect=(0, 0.03, 1, 1))
    fig.savefig(path)
    plt.close(fig)


def main() -> None:
    import duckdb

    OUT.mkdir(parents=True, exist_ok=True)
    con = duckdb.connect("retail.duckdb", read_only=True)
    ret = con.execute("""
        SELECT cohort_month, months_since_first, retention_rate
        FROM mart_cohort_retention
        WHERE NOT is_left_censored_cohort
    """).fetchdf()
    gaps = con.execute("""
        SELECT days_since_previous FROM mart_purchase_gaps
        WHERE days_since_previous IS NOT NULL
    """).fetchdf().days_since_previous
    thresholds = con.execute("SELECT * FROM mart_churn_thresholds").fetchdf().iloc[0]
    seg = con.execute("""
        SELECT rfm_segment, COUNT(*) AS customers, SUM(net_revenue) AS net_revenue
        FROM mart_rfm GROUP BY rfm_segment
    """).fetchdf()
    curve = con.execute("SELECT * FROM mart_second_purchase_curve").fetchdf()
    con.close()

    cohort_heatmap(ret, OUT / "fig1_cohort_retention.png")
    gap_histogram(gaps, thresholds.at_risk_after_days, thresholds.lapsed_after_days,
                  OUT / "fig2_purchase_gaps.png")
    segment_bars(seg, OUT / "fig3_segments.png")
    second_purchase_curve(curve, thresholds.at_risk_after_days, OUT / "fig4_second_purchase.png")
    print(f"Figures written to {OUT}/")


if __name__ == "__main__":
    main()
