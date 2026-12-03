# Why Do 97% of Customers Never Come Back? Olist E-commerce Retention Analysis

**SQL · Python (pandas, matplotlib) · Excel · Tableau / Power BI**

#Live Dashboards
delivery and reviews
(https://public.tableau.com/app/profile/harshitha.kancharla/viz/OlistRetentionAnalysis_17962950250600/DeliveryandReviews?publish=yes)
overview
(https://public.tableau.com/app/profile/harshitha.kancharla/viz/OlistRetentionAnalysis_17962950250600/overview?publish=yes)
product and regions
(https://public.tableau.com/app/profile/harshitha.kancharla/viz/OlistRetentionAnalysis_17962950250600/ProductsandRegions?publish=yes)

## Business Problem
Olist is a Brazilian online marketplace. Almost every customer buys once and never returns. This project asks:

1. How bad is the retention problem, really?
2. Do late deliveries and bad reviews explain it?
3. Where should the business focus to fix it?

## Dataset
[Olist Brazilian E-Commerce Public Dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) (Kaggle): 99,441 orders from Sep 2016 to Oct 2018, across 7 relational tables (customers, orders, order items, reviews, products, sellers, payments). Raw files are not included in this repo; download them from Kaggle.

## Approach
- Loaded all tables into SQLite and wrote 24 queries (`sql/olist_analysis.sql`) using joins, CTEs, window functions (`RANK`, `ROW_NUMBER`, `COUNT OVER`) and cohort analysis
- Used `customer_unique_id` (not `customer_id`, which changes on every order) to identify real customers
- Analyzed delivered orders only; delivery delay = actual delivery date minus estimated date
- Averaged reviews per order, since some orders have more than one
- `analysis.py` reproduces every result and chart from the raw CSVs

## Key Findings

### 1. Retention is extremely low
- Only **2,801 of 93,358 customers (3.0%)** ever placed a second order
- Even among customers with 13+ months of follow-up, the repeat rate is only **4.9%**
- **30.5%** of "repeat" customers placed their second order on the *same day* (likely split orders). Counting only customers who returned on a later day, the true return rate is about **2.1%**

![repeat](charts/1_repeat_vs_onetime.png)

### 2. Late delivery is the biggest driver of bad reviews
| Delivery vs promised date | Avg review | % of orders with 1-2 stars |
|---|---|---|
| On time or early | 4.29 | 9.2% |
| 1-3 days late | 3.77 | 19.1% |
| 4-7 days late | 2.32 | 61.3% |
| 8+ days late | 1.73 | 78.5% |

Late orders are only **8%** of orders but account for **34%** of all 1-2 star reviews.

![delay](charts/2_delay_vs_review.png)

### 3. But bad experiences do NOT explain why customers don't return
This was the surprise. My starting hypothesis was *late delivery → bad review → customer never returns*. The data confirms the first half but **not the second**:

| First-order review | Repeat rate |
|---|---|
| 1-2 stars | 2.84% |
| 3 stars | 2.98% |
| 4-5 stars | 3.02% |

| First delivery | Repeat rate |
|---|---|
| On time or early | 3.04% |
| 1-7 days late | 2.41% |
| 8+ days late | 2.64% |

Happy customers return at almost the same low rate as unhappy ones. Lateness lowers repeat purchase slightly, but it is not the main cause. Non-return looks structural: infrequent, one-off purchases (furniture, appliances) and no visible re-engagement.

![review](charts/7_repeat_by_review.png)

### 4. Delivery problems are concentrated geographically
- Late-delivery rate is **23.9% in Alagoas (AL)**, **19.7% in Maranhão (MA)**, and 14-16% in PI, CE, SE and BA, versus about **5-6%** in SP, MG and PR
- These six northeastern states are about 7% of orders but **13% of all late orders**
- A handful of high-volume sellers also stand out, with 20-30% late rates (Query 17)

![states](charts/4_late_rate_by_state.png)

### 5. Repeat customers are worth about 2x, but they are rare
- Repeat customers spend **R$260** on average vs **R$138** for one-time customers (1.9x)
- Yet repeat customers are only **5.5%** of total revenue (R$0.73M of R$13.2M)
- **68%** of repeat customers buy again within 90 days, so the re-engagement window is short
- Highest-repeat first categories: home appliances (9.0%), fashion bags and accessories (5.7%), fashion shoes (4.9%), against a 3.0% average

![time](charts/6_time_to_second_order.png)
![category](charts/5_repeat_by_category.png)

## Recommendations
1. **Recalibrate delivery estimates in the Northeast** (AL, MA, PI, CE, SE, BA). Showing realistic delivery dates is cheaper than faster logistics and removes the "late" experience that produces a third of bad reviews.
2. **Add a seller scorecard.** Flag high-volume sellers with 20%+ late rates and below-average reviews for coaching or ranking penalties.
3. **Build a re-engagement program for the first 90 days** (email or coupon after delivery, cross-sell in high-repeat categories). Test it with an A/B experiment, because the data shows satisfaction alone will not bring customers back.
4. **Size the prize before investing.** Back-of-envelope: lifting the repeat rate from 3.0% to 4.0% means about 930 extra repeat customers. At about R$122 extra revenue per repeat customer (R$260 minus R$138), that is roughly **R$114K, or ~0.9% of revenue**. This is an illustrative estimate, not a forecast.

## Assumptions and Limitations
- Correlation is not causation. Late delivery is strongly linked to bad reviews, but other factors may play a role
- Data covers only Sep 2016 to Oct 2018 from one marketplace; customers acquired late in the period had little time to return (see the 13+ month check)
- Same-day second orders (30.5% of "repeat") likely reflect split carts, so the headline 3.0% slightly overstates genuine returns
- Reviews are optional, so there may be selection bias
- No marketing, pricing or loyalty-program data was available, so I could not test why customers don't return
- The category-translation table was recreated manually (`data/category_translation.csv`); the English names may differ slightly from Kaggle's official file

## Repo Structure
```
├── analysis.py        reproduces everything from the raw CSVs
├── sql/               olist_analysis.sql (24 queries)
├── results/           CSV output of every query (Q1.csv ... Q24.csv)
├── charts/            8 charts used above
├── data/              category_translation.csv (raw Kaggle files not included)
└── dashboard/         dashboard screenshots + link (add yours)
```

## How to Run
```bash
pip install pandas matplotlib
python analysis.py /path/to/olist/csv/folder
```

## What I Learned
Starting with a clean hypothesis and then having the data partly disprove it was the most valuable part of this project. It changed my recommendation from "improve satisfaction" to "fix delivery promises *and* build re-engagement," which is a much more useful answer for the business. Next steps: RFM segmentation and a churn/repeat-purchase model in Python.
