# Portfolio companies — KPIs, papers, gaps and valuations

Use this guide for any question about one portfolio company or several: its KPIs and trend, a chart of them, actual against
budget, which KPIs or papers it has sent and what is missing, what its board notes, quarterly updates or IC note say, why a
figure moved, why a paper and a record disagree, or what to ask at its next board meeting.

## Pick the lookup

| The user asks | Lookup |
|---|---|
| A KPI's trend, growth, margin, budget, ranking | `compare_portfolio_kpis` |
| "Plot", "chart", "graph" | `compare_portfolio_kpis`, then draw_kpi_chart with the same KPIs |
| One KPI against another across companies ("margin against growth") | `compare_kpi_against_kpi`, then draw_kpi_chart with the two KPIs and against true |
| The latest figure of every company, whatever its date | `compare_portfolio_kpis` with latest each_company |
| Whether the portfolio's total rose or fell | `compare_portfolio_kpis` with combine and same_companies |
| How much of our value is loss making, behind budget, or without approved figures | `value_by_kpi_result` |
| What boards across companies asked for, or keep worrying about | `board_requests` |
| What one company has sent, what is missing, which papers there are | `company_submissions` |
| Who is late or was chased, across companies; notes beside the figures | `list_kpi_reports` |
| What a paper says | `find_in_company_documents` |
| Preparing for a board meeting | `prepare_board_meeting`, once, before anything else |
| Which cost line moved a margin | `explain_margin_change` |
| What the board asked for or the company promised, and what came of it | `promises_and_results` |
| Whether the papers agree with our figures | `check_papers_against_kpis` |
| Cash runway; our share of revenue or profit | `compare_portfolio_kpis` with KPI "Cash runway", or with our_share |
| What we noted about a company | `list_notes` with record_type Investor and the company's id |
| The price of a holding, its date, the price before, a share split | `compare_portfolio_holdings` with view marks |
| How a price moved over the years | `list_valuations` |
| Cost, value and multiple on several dates | `compare_portfolio_holdings` with as_of_dates |
| What we paid or sold at against our own valuation | `compare_portfolio_holdings` with view price_check. Give the facts; never call a deal cheap, dear or too early |
| What a quarter's valuations still need | `compare_portfolio_holdings` with view checklist |
| Whether a fund is inside its limits, and what is being done about a breach | `check_fund_limits` |
| How much more a fund can put into one company, and what a purchase of a given size would do to its limits | `check_company_room` |
| Who owns a company; our share fund by fund or round by round; after a new round | `get_cap_table`, with view over_rounds or new_round. Voting rights and preferences are not recorded there |
| Companies without a cap table, or one that differs from our funds' records | `get_cap_table` with view against_holdings |

Find the company's id with `list_portfolio_companies` first.

## KPIs and charts

- "Key KPIs", with none named, are Revenue, EBITDA and PAT, then the one or two counts the company runs on (stores, orders,
  borrowers). Say which you chose.
- A margin has a scale of its own. Never describe a percentage and an amount as if they were on one axis.
- A period whose note says no approved figure is on record is a gap: say which one. Never join across it, estimate it, or call it zero.
- A budget may start later than the figures. Say from when there is one.
- For a quarter that fell, compare with a year ago as well as the quarter before: many businesses have a weak quarter every year.
- reported_name is what the company itself calls a KPI. When it is there, use the company's name and give the standard one in brackets.
- "Latest" across companies is the newest period most have reported: name it, and name who is behind. With latest each_company the dates
  differ, so give each one's date.
- A handful of points on a KPI-against-KPI chart shows where companies sit, never that one figure drives the other. Name who is not on it.
- One KPI over another ("Revenue / Store Count") is a KPI you can ask for. Never divide or subtract yourself.

## Papers

- Pass as_of to read only the papers of one period, for example a promise made in the update for March 2026. Pass document_name for one
  kind of paper, such as IC Note or Board Meeting.
- To see whether something the board asked for ever came, read the board notes of each quarter, then look for the thing itself in
  the later papers. Say "none is on record here", never "they did not send it".
- A target or a plan in a paper is what the company intends. Never give it as a result. Set it against the KPI for that period.
- When a paper and a KPI disagree, give both figures with their dates, then look for the reason: the comment beside the figure
  (`list_kpi_reports`), or a share split (`compare_portfolio_holdings`, view marks: price_before_split).
- When a figure is missing, a later presentation often shows the last four quarters. Give what it says as the paper's figure, by
  name, and say it is not a KPI on record.
- Which paper a figure came from is not recorded. Say so, then name the papers filed for that period.
- Give a cause only as what a named paper or a comment says. Figures that moved together are not each other's cause.

- For a promise, give the words, when they were said and the figure beside them. Never say it was kept or broken.
- When papers and records differ, say how many figures agreed as well, and never say which of the two is right.

## Judgement

- A margin lookup says which cost line moved, not why. Look for the reason in the papers, and say when none is given.
- A runway is "at this rate", never a forecast, and new funding hides part of the burn.
- A note is what one person wrote. Give its date and author.

- Opening many new outlets while each earns less is a fact to show, not a verdict: give the figures and leave the decision to the user.
- For what to ask at a board meeting, give three or four questions, each resting on a figure or a passage you found, with its period.
- Figures not approved yet may be quoted only if you say so. You cannot approve them, chase a company or send anything: name the screen.
