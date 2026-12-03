# Dashboard + GitHub: Step by Step

## Part 1: Build the dashboard (Tableau Public, free, gives you a live link)

### Setup
1. Download **Tableau Public** (free) from public.tableau.com and create an account
2. Open Tableau Public, click **Text file** under "Connect", and pick a CSV from the `results/` folder

You'll use one small CSV per chart. This is simpler than connecting to the database, and it is exactly what an analyst does with query outputs.

### Page 1: Overview ("How big is the retention problem?")
| Element | Data file | How |
|---|---|---|
| 4 KPI cards: Orders, Customers, Revenue, Avg Order Value | `Q4.csv` | Drag each measure to Text |
| Repeat rate card (3.0%) | `Q9.csv` | `repeat_rate_pct` to Text |
| Monthly revenue line | `Q5.csv` | `month` to Columns, `revenue` to Rows |
| One-time vs repeat bar | `Q9.csv` | `one_time_customers` and `repeat_customers` |

### Page 2: Products and Regions
| Element | Data file |
|---|---|
| Top categories by revenue (bar) | `Q6.csv` |
| Revenue by state (map: set `customer_state` as State/Province, or a bar chart) | `Q7.csv` |
| Repeat rate by first category (bar) | `Q11.csv` |

### Page 3: Delivery and Reviews (the story page)
| Element | Data file |
|---|---|
| Avg review by delivery bucket (bar) | `Q14.csv` |
| % bad reviews by delivery bucket (bar) | `Q21.csv` |
| Late rate by state (bar, color red above 13%) | `Q23.csv` |
| Repeat rate by first-order rating (bar, shows it's flat) | `Q15.csv` |

### Finishing touches
- Add a **text box title** on each page stating the insight, not just the topic. For example: "Late orders are 8% of orders but 34% of bad reviews"
- Use the same 2-3 colors everywhere (blue for normal, red for problems)
- Put KPI cards at the top of each page
- Add one filter if you like (for example state on Page 3)
- Click **File → Save to Tableau Public**, then copy the link into your README and resume
- Take 3 screenshots, save them into a `dashboard/` folder, and name them `overview.png`, `products_regions.png`, `delivery_reviews.png`

### If you prefer Power BI (Windows only)
Use **Get Data → Text/CSV** with the same files. Power BI's free version publishes to a work/school account only, so it won't give you a public link. Take screenshots and publish a short demo video instead.

---

## Part 2: Put it on GitHub

1. Go to **github.com** and sign up (free)
2. Click **+ → New repository**
3. Name it `olist-retention-analysis`, set it to **Public**, tick **Add a README**, click **Create**
4. Click **Add file → Upload files**
5. Drag in everything from the `olist-retention-project` folder (README.md, analysis.py, sql/, results/, charts/, data/category_translation.csv, requirements.txt, dashboard/)
   - **Do NOT upload the raw Kaggle CSVs.** They're large, and the license restricts redistribution. The README links to Kaggle instead
6. Write the commit message "Add project" and click **Commit changes**
7. Replace the auto-generated README with the one from this folder, and check that the charts show up
8. Edit the README to paste in your dashboard link and screenshots
9. On your GitHub profile, **pin** this repository

## Part 3: Final polish (about 1 hour)
- Add the repo and dashboard links to your resume and LinkedIn
- Post the LinkedIn text from `RESUME_AND_INTERVIEW_GUIDE.md`, with 1-2 charts attached
- Practice the 2-minute pitch
