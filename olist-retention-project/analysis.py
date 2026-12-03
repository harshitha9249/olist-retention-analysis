"""
Olist E-commerce Retention Analysis - reproducible pipeline.

Usage:
    python analysis.py /path/to/folder/with/olist/csvs

What it does:
  1. Loads the Olist CSV files into a SQLite database
  2. Runs every query in sql/olist_analysis.sql and saves each result to results/Qn.csv
  3. Draws the charts used in the README into charts/

Requires: pandas, matplotlib  (pip install pandas matplotlib)
"""
import os
import re
import sqlite3
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

HERE = os.path.dirname(os.path.abspath(__file__))
DATA_DIR = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "data")
DB_PATH = os.path.join(HERE, "olist.db")
RES = os.path.join(HERE, "results")
CHT = os.path.join(HERE, "charts")
os.makedirs(RES, exist_ok=True)
os.makedirs(CHT, exist_ok=True)

TABLES = {
    "customers": "olist_customers_dataset.csv",
    "orders": "olist_orders_dataset.csv",
    "order_items": "olist_order_items_dataset.csv",
    "payments": "olist_order_payments_dataset.csv",
    "reviews": "olist_order_reviews_dataset.csv",
    "products": "olist_products_dataset.csv",
    "sellers": "olist_sellers_dataset.csv",
}


def build_database():
    if os.path.exists(DB_PATH):
        os.remove(DB_PATH)
    con = sqlite3.connect(DB_PATH)
    for table, fname in TABLES.items():
        df = pd.read_csv(os.path.join(DATA_DIR, fname))
        df.to_sql(table, con, index=False)
        print(f"loaded {table:12s} {df.shape}")
    # category translation: use official file if present, else the one shipped in this repo
    official = os.path.join(DATA_DIR, "product_category_name_translation.csv")
    fallback = os.path.join(HERE, "data", "category_translation.csv")
    tr = pd.read_csv(official if os.path.exists(official) else fallback)
    tr.to_sql("category_translation", con, index=False)
    for stmt in [
        "CREATE INDEX i_orders_cust ON orders(customer_id)",
        "CREATE INDEX i_items_order ON order_items(order_id)",
        "CREATE INDEX i_items_prod ON order_items(product_id)",
        "CREATE INDEX i_rev_order ON reviews(order_id)",
        "CREATE INDEX i_cust_id ON customers(customer_id)",
    ]:
        con.execute(stmt)
    con.commit()
    return con


def run_queries(con):
    sql = open(os.path.join(HERE, "sql", "olist_analysis.sql")).read()
    parts = re.split(r"(?m)^-- (Q\d+)\.", sql)
    results = {}
    for i in range(1, len(parts), 2):
        name, body = parts[i], parts[i + 1]
        lines = body.split("\n")[1:]  # drop the rest of the title line
        code = "\n".join(l for l in lines if not l.strip().startswith("--"))
        stmt = code.split(";")[0]
        df = pd.read_sql(stmt, con)
        df.to_csv(os.path.join(RES, f"{name}.csv"), index=False)
        results[name] = df
        print(f"{name}: {df.shape}")
    return results


# ---------- charts ----------
BLUE, RED, GREY, GREEN = "#2b6cb0", "#c53030", "#a0aec0", "#2f855a"


def style(ax, title, xlabel="", ylabel=""):
    ax.set_title(title, fontsize=13, fontweight="bold", loc="left")
    ax.set_xlabel(xlabel)
    ax.set_ylabel(ylabel)
    ax.spines[["top", "right"]].set_visible(False)


def save(fig, name):
    fig.tight_layout()
    fig.savefig(os.path.join(CHT, name), dpi=160)
    plt.close(fig)


def make_charts(r):
    # 1. one-time vs repeat
    q9 = r["Q9"].iloc[0]
    fig, ax = plt.subplots(figsize=(6, 4))
    ax.bar(["One-time", "Repeat"], [q9.one_time_customers, q9.repeat_customers], color=[GREY, BLUE])
    for i, v in enumerate([q9.one_time_customers, q9.repeat_customers]):
        ax.text(i, v, f"{v:,.0f}", ha="center", va="bottom")
    style(ax, f"Only {q9.repeat_rate_pct:.1f}% of customers ever buy again", ylabel="Customers")
    save(fig, "1_repeat_vs_onetime.png")

    # 2. delivery delay vs review
    q14 = r["Q14"]
    fig, ax = plt.subplots(figsize=(7, 4))
    colors = [GREEN, "#d69e2e", "#dd6b20", RED]
    ax.bar(q14.delivery_bucket.str[3:], q14.avg_review_score, color=colors)
    for i, v in enumerate(q14.avg_review_score):
        ax.text(i, v, f"{v:.2f}", ha="center", va="bottom")
    ax.set_ylim(0, 5)
    style(ax, "Late delivery destroys review scores", ylabel="Average review (1-5)")
    plt.setp(ax.get_xticklabels(), rotation=0, fontsize=9)
    save(fig, "2_delay_vs_review.png")

    # 3. bad-review share by bucket
    q21 = r["Q21"]
    fig, ax = plt.subplots(figsize=(7, 4))
    ax.bar(q21.delivery_bucket.str[3:], q21.bad_review_pct, color=colors)
    for i, v in enumerate(q21.bad_review_pct):
        ax.text(i, v, f"{v:.0f}%", ha="center", va="bottom")
    style(ax, "% of orders getting a 1-2 star review", ylabel="% of orders")
    plt.setp(ax.get_xticklabels(), rotation=0, fontsize=9)
    save(fig, "3_bad_review_share.png")

    # 4. late rate by state
    q23 = r["Q23"].sort_values("late_rate_pct")
    fig, ax = plt.subplots(figsize=(7, 6))
    cols = [RED if v >= 13 else BLUE for v in q23.late_rate_pct]
    ax.barh(q23.state, q23.late_rate_pct, color=cols)
    style(ax, "Late-delivery rate by customer state", xlabel="% of orders delivered late")
    save(fig, "4_late_rate_by_state.png")

    # 5. repeat rate by first category
    q11 = r["Q11"].head(10).sort_values("repeat_rate_pct")
    fig, ax = plt.subplots(figsize=(8, 5))
    ax.barh(q11.category, q11.repeat_rate_pct, color=BLUE)
    ax.axvline(r["Q9"].iloc[0].repeat_rate_pct, color=RED, linestyle="--")
    ax.text(r["Q9"].iloc[0].repeat_rate_pct, -0.7, " overall avg", color=RED, fontsize=9)
    style(ax, "Repeat rate by category of first order (top 10, 200+ customers)", xlabel="% who buy again")
    save(fig, "5_repeat_by_category.png")

    # 6. time to second purchase
    q19 = r["Q19"]
    fig, ax = plt.subplots(figsize=(7, 4))
    ax.bar(q19.time_to_second_order.str[3:], q19.pct_of_repeat_customers, color=BLUE)
    for i, v in enumerate(q19.pct_of_repeat_customers):
        ax.text(i, v, f"{v:.0f}%", ha="center", va="bottom")
    style(ax, "When do repeat customers come back?", ylabel="% of repeat customers")
    save(fig, "6_time_to_second_order.png")

    # 7. repeat rate by first-order review rating
    q15 = r["Q15"]
    fig, ax = plt.subplots(figsize=(6.5, 4))
    ax.bar(q15.first_order_rating.str[3:], q15.repeat_rate_pct, color=[RED, "#d69e2e", GREEN])
    for i, v in enumerate(q15.repeat_rate_pct):
        ax.text(i, v, f"{v:.2f}%", ha="center", va="bottom")
    ax.set_ylim(0, 5)
    style(ax, "Repeat rate barely changes with satisfaction", ylabel="% who buy again")
    save(fig, "7_repeat_by_review.png")

    # 8. monthly revenue
    q5 = r["Q5"]
    q5 = q5[q5.month >= "2017-01"]
    fig, ax = plt.subplots(figsize=(9, 4))
    ax.plot(q5.month, q5.revenue / 1000, color=BLUE, marker="o")
    ax.set_xticks(range(0, len(q5), 2))
    ax.set_xticklabels(q5.month.iloc[::2], rotation=45, ha="right", fontsize=8)
    style(ax, "Monthly revenue (delivered orders)", ylabel="Revenue (R$ thousands)")
    save(fig, "8_monthly_revenue.png")


if __name__ == "__main__":
    con = build_database()
    results = run_queries(con)
    make_charts(results)
    print("done: see results/ and charts/")
