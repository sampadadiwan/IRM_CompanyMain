# 20261229-104323-local-load (A) against 20261229-105429-rust-load (B)

| Part | A CPU cores (mean) | B CPU cores | A peak MB | B peak MB |
|---|---|---|---|---|
| puma | 3.34 | 2.41 | 6189 | 6061 |
| sidekiq | 0.23 | 0.31 | 1018 | 1282 |
| mysqld | 0.8 | 1.41 | 1435 | 1819 |
| irm-rs |  | 0.4 |  | 97 |

| Screen | A p95 ms | B p95 ms | B answered by Rust | Requests A / B |
|---|---|---|---|---|
| sign_in_form | 25842 | 34907 |  | 53 / 53 |
| funds record frame:fund_loans_frame | 24363 | 3981 |  | 70 / 57 |
| investor_kycs sort frame:investor_kyc_analytics_frame | 15091 | 8836 |  | 32 / 50 |
| capital_distribution_payments export | 14422 | 4062 |  | 40 / 40 |
| investor_kycs record | 13567 | 1339 |  | 31 / 67 |
| investors record | 12812 | 1505 |  | 99 / 161 |
| funds record frame:evergreen_dealing_frame | 11381 | 814 |  | 34 / 70 |
| sign_in | 9989 | 8357 |  | 106 / 106 |
| funds record frame:fund_compliance_tab | 9606 | 891 |  | 174 / 168 |
| funds record | 9038 | 1813 |  | 425 / 641 |
| documents page 2 frame:document_12814_row_actions | 8843 | 263 |  | 8 / 9 |
| compliance | 7883 | 2171 |  | 21 / 49 |
| documents record | 6382 | 1264 |  | 31 / 67 |
| capital_calls record | 6253 | 1567 |  | 84 / 169 |
| documents export | 5814 | 3163 |  | 33 / 38 |
| capital_distributions record | 5696 | 1101 |  | 78 / 155 |
| workflow_templates | 5491 | 1182 |  | 28 / 45 |
| capital_commitments record frame:document_1152_row_actions | 5265 | 58 | yes | 2 / 3 |
| capital_distributions record frame:documents_tree_frame | 5243 | 1461 | yes | 66 / 129 |
| compliance/duties | 5231 | 156 | yes | 21 / 49 |
| allocation form | 4613 | 1737 |  | 10 / 21 |
| capital_commitments | 4437 | 112 | yes | 122 / 208 |
| expression_of_interests | 4432 | 80 | yes | 35 / 70 |
| capital_remittances export | 4424 | 1218 |  | 34 / 49 |
| investors | 4344 | 148 | yes | 127 / 194 |
| portfolio_investments search | 4284 | 76 | yes | 25 / 46 |
| capital_commitments record frame:capital_remittances_frame | 4245 | 97 | yes | 82 / 163 |
| users | 4239 | 96 | yes | 28 / 45 |
| capital_distributions | 4079 | 82 | yes | 98 / 177 |
| lp capital_commitments record | 4032 | 1203 |  | 180 / 237 |
| capital_remittances record | 3967 | 708 |  | 72 / 142 |
| capital_distribution_payments search | 3939 | 66 | yes | 30 / 41 |
| capital_commitments record | 3891 | 1831 |  | 82 / 163 |
| deals | 3883 | 60 | yes | 35 / 70 |
| tasks | 3881 | 156 | yes | 28 / 45 |
| investment_opportunities | 3864 | 83 | yes | 35 / 70 |
| account_entries search | 3826 | 87 | yes | 30 / 44 |
| ratios form | 3773 | 3004 |  | 10 / 21 |
| capital_distribution_payments record | 3744 | 769 |  | 72 / 142 |
| events | 3719 | 128 | yes | 28 / 45 |
| compliance frame:compliance_hub_facts_frame | 3713 | 118 | yes | 21 / 49 |
| folders | 3632 | 907 |  | 31 / 67 |
| compliance frame:compliance_hub_duties_frame | 3526 | 144 | yes | 21 / 49 |
| documents | 3522 | 282 | yes | 54 / 106 |
| capital_distribution_payments record frame:agent-chat-30 | 3517 | 375 |  | 9 / 21 |
| capital_commitments record frame:fund_units_frame | 3516 | 93 | yes | 82 / 163 |
| deals record | 3514 | 1474 |  | 35 / 70 |
| compliance/register | 3487 | 96 | yes | 21 / 49 |
| dashboard | 3450 | 1545 |  | 130 / 217 |
| capital_commitments search | 3441 | 77 | yes | 40 / 45 |
| capital_calls | 3431 | 92 | yes | 105 / 212 |
| funds record frame:fs_tab_content | 3366 | 709 |  | 391 / 571 |
| investors search | 3329 | 90 | yes | 28 / 33 |
| funds | 3290 | 150 | yes | 245 / 413 |
| capital_commitments sort | 3234 | 199 | yes | 40 / 45 |
| investor_kycs filter | 3212 | 125 | yes | 32 / 50 |
| investor_kycs | 3200 | 118 | yes | 63 / 117 |
| capital_calls search | 3171 | 70 | yes | 23 / 49 |
| remittances job | 3160 | 1810 |  | 16 / 30 |
| capital_remittances | 3152 | 408 | yes | 95 / 188 |
| custom_notifications | 3136 | 928 |  | 28 / 45 |
| tasks record | 3095 | 982 |  | 28 / 45 |
| documents filter frame:document_12839_row_actions | 3074 | 48 | yes | 8 / 9 |
| capital_distribution_payments filter | 3066 | 203 | yes | 30 / 41 |
| side_letters | 3042 | 706 |  | 31 / 67 |
| capital_distribution_payments | 2996 | 218 | yes | 102 / 183 |
| lp capital_commitments | 2977 | 765 |  | 217 / 263 |
| portfolio_investments record | 2963 | 1611 |  | 60 / 79 |
| approvals | 2942 | 110 | yes | 28 / 45 |
| capital_commitments frame:agent-chat-30 | 2924 | 968 |  | 15 / 27 |
| compliance frame:compliance_hub_packs_frame | 2907 | 116 | yes | 21 / 49 |
| capital_calls record frame:documents_tree_frame | 2889 | 325 | yes | 80 / 157 |
| aggregate_portfolio_investments record | 2857 | 1454 |  | 60 / 79 |
| account_entries filter | 2819 | 81 | yes | 30 / 44 |
| capital_distribution_payments page 2 | 2760 | 174 | yes | 30 / 41 |
| funds record frame:portfolio_dashboard_frame | 2744 | 1169 |  | 425 / 641 |
| form_types | 2682 | 832 |  | 28 / 45 |
| lp capital_remittances record | 2678 | 792 |  | 179 / 226 |
| capital_distributions export | 2670 | 668 |  | 21 / 40 |
| capital_calls export | 2643 | 563 |  | 27 / 32 |
| documents search | 2634 | 1382 |  | 23 / 39 |
| capital_commitments export | 2622 | 764 |  | 31 / 52 |
| investors sort | 2610 | 207 | yes | 28 / 33 |
| compliance/register frame:register_closed_frame | 2578 | 131 | yes | 21 / 49 |
| compliance/requests frame:approvals_waiting_frame | 2563 | 720 |  | 21 / 49 |
| investor_kycs record frame:kyc_datas_frame | 2557 | 549 |  | 31 / 67 |
| capital_distributions sort | 2531 | 118 | yes | 26 / 35 |
| portfolio_investments | 2529 | 116 | yes | 85 / 125 |
| capital_commitments record frame:account_entries_frame | 2529 | 101 | yes | 82 / 163 |
| documents sort | 2506 | 2048 |  | 23 / 39 |
| investor_kycs search | 2501 | 113 | yes | 32 / 50 |
| fund_formulas | 2497 | 277 | yes | 105 / 175 |
| capital_remittances sort | 2452 | 487 | yes | 23 / 46 |
| tasks record frame:tasks_frame | 2424 | 70 | yes | 28 / 45 |
| import_uploads | 2422 | 660 |  | 28 / 45 |
| funds record frame:evergreen_investors_frame | 2384 | 702 |  | 34 / 70 |
| interests | 2373 | 69 | yes | 35 / 70 |
| valuations | 2347 | 127 | yes | 60 / 79 |
| secondary_sales | 2341 | 76 | yes | 35 / 70 |
| documents record frame:reading_activity | 2339 | 113 | yes | 31 / 67 |
| compliance/register frame:register_open_frame | 2312 | 123 | yes | 21 / 49 |
| capital_calls record frame:call_workflow_frame | 2267 | 834 |  | 68 / 132 |
| investor_notices | 2260 | 67 | yes | 31 / 67 |
| portfolio_investments export | 2255 | 4917 |  | 29 / 53 |
| compliance frame:compliance_hub_approvals_frame | 2249 | 596 |  | 21 / 49 |
| lp funds | 2246 | 711 |  | 217 / 263 |
| funds record frame:evergreen_subscriptions_frame | 2246 | 667 |  | 34 / 70 |
| portfolio_investments filter | 2240 | 119 | yes | 25 / 46 |
| fund fund_ratios | 2239 | 154 | yes | 130 / 217 |
| investors record frame:notes_frame | 2239 | 132 | yes | 99 / 161 |
| allocation form frame:tasks_frame | 2233 | 116 | yes | 10 / 21 |
| lp capital_remittances | 2225 | 854 |  | 217 / 263 |
| capital_distribution_payments sort | 2211 | 317 | yes | 30 / 41 |
| reports | 2209 | 80 | yes | 28 / 45 |
| capital_distribution_payments search frame:agent-chat-30 | 2205 | 448 |  | 6 / 8 |
| capital_calls record frame:agent-chat-30 | 2203 | 415 |  | 9 / 21 |
| form_types frame:agent-chat-320 | 2196 | 384 |  | 28 / 45 |
| lp dashboard | 2182 | 1149 |  | 217 / 263 |
| kpi_reports record | 2172 | 1183 |  | 60 / 79 |
| capital_commitments record frame:agent-chat-30 | 2164 | 462 |  | 9 / 21 |
| investor_accesses | 2152 | 93 | yes | 31 / 67 |
| documents sort frame:document_12843_row_actions | 2143 | 361 |  | 8 / 9 |
| documents filter | 2124 | 1928 |  | 23 / 39 |
| deals record frame:deal_investors_frame | 2111 | 83 | yes | 35 / 70 |
| fund fund_units | 2102 | 128 | yes | 130 / 217 |
| funds record frame:evergreen_fees_frame | 2083 | 1114 |  | 34 / 70 |
| investors export | 2067 | 477 |  | 33 / 44 |
| capital_distributions filter | 2062 | 80 | yes | 26 / 35 |
| deals record frame:deal_activities_frame | 2060 | 114 | yes | 35 / 70 |
| compliance/requests | 2008 | 893 |  | 21 / 49 |
| portfolio_investments sort | 1996 | 109 | yes | 25 / 46 |
| deals record frame:documents_tree_frame | 1984 | 127 | yes | 35 / 70 |
| notes | 1961 | 91 | yes | 28 / 45 |
| compliance/register frame:register_all_frame | 1954 | 120 | yes | 21 / 49 |
| interests frame:agent-chat-320 | 1936 | 297 |  | 35 / 70 |
| capital_commitments page 2 | 1930 | 99 | yes | 40 / 45 |
| lp capital_commitments record frame:investor_kycs_frame | 1928 | 786 |  | 178 / 215 |
| statement job | 1896 | 1377 |  | 20 / 42 |
| capital_commitments record frame:commitment_adjustments_frame | 1886 | 81 | yes | 82 / 163 |
| funds record frame:evergreen_redemptions_frame | 1886 | 857 |  | 34 / 70 |
| capital_distributions search | 1873 | 107 | yes | 26 / 35 |
| capital_commitments record frame:tasks_frame | 1862 | 56 | yes | 82 / 163 |
| investment_instruments record | 1853 | 1558 |  | 60 / 79 |
| capital_commitments record frame:document_1151_row_actions | 1834 | 17 | yes | 1 / 2 |
| ratios job | 1826 | 577 |  | 20 / 42 |
| fund capital_calls | 1817 | 101 | yes | 130 / 217 |
| fund capital_distributions | 1798 | 96 | yes | 130 / 217 |
| investors search frame:investor_analytics_frame | 1787 | 416 |  | 28 / 33 |
| tasks record frame:agent-chat-320 | 1786 | 961 |  | 28 / 45 |
| capital_commitments filter | 1773 | 115 | yes | 40 / 45 |
| deals record frame:events_calendar | 1766 | 79 | yes | 35 / 70 |
| documents sort frame:document_12842_row_actions | 1764 | 126 |  | 8 / 9 |
| investors page 2 frame:investor_analytics_frame | 1762 | 362 |  | 28 / 33 |
| compliance/duties frame:agent-chat-320 | 1755 | 552 |  | 21 / 49 |
| deals record frame:tasks_frame | 1755 | 130 | yes | 70 / 140 |
| investors record frame:investments_frame | 1735 | 75 | yes | 99 / 161 |
| kpi_reports | 1730 | 123 | yes | 60 / 79 |
| lp documents | 1725 | 592 |  | 217 / 263 |
| capital_remittances page 2 | 1718 | 382 | yes | 23 / 46 |
| capital_distributions frame:agent-chat-30 | 1692 | 669 |  | 11 / 25 |
| investor_kycs sort | 1669 | 161 | yes | 32 / 50 |
| capital_commitments record frame:agent-chat-320 | 1668 | 326 |  | 10 / 21 |
| documents record frame:task_list | 1640 | 123 | yes | 31 / 67 |
| compliance frame:compliance_hub_setup_frame | 1632 | 654 |  | 21 / 49 |
| capital_calls page 2 | 1632 | 65 | yes | 18 / 34 |
| documents frame:document_19681_row_actions | 1628 | 65 | yes | 8 / 9 |
| capital_commitments record frame:task_list | 1615 | 85 | yes | 82 / 163 |
| fund capital_commitments | 1615 | 102 | yes | 130 / 217 |
| capital_remittances record frame:agent-chat-30 | 1608 | 354 |  | 9 / 21 |
| capital_commitments record frame:document_12746_row_actions | 1607 | 13 | yes | 1 / 1 |
| capital_remittances record frame:remittance_actions_frame | 1603 | 814 |  | 72 / 142 |
| funds record frame:documents_tree_frame | 1601 | 135 | yes | 425 / 641 |
| capital_distributions record frame:tasks_frame | 1598 | 67 | yes | 72 / 142 |
| capital_calls frame:agent-chat-30 | 1577 | 751 |  | 11 / 25 |
| compliance frame:compliance_hub_register_frame | 1575 | 109 | yes | 21 / 49 |
| offers | 1574 | 85 | yes | 35 / 70 |
| lp capital_distribution_payments | 1558 | 701 |  | 217 / 263 |
| capital_distributions record frame:portfolio_investments_frame | 1557 | 60 | yes | 2 / 4 |
| documents sort frame:document_19681_row_actions | 1557 | 36 | yes | 8 / 9 |
| funds record frame:tasks_frame | 1554 | 69 | yes | 425 / 641 |
| lp capital_commitments record frame:capital_remittances_frame | 1546 | 865 |  | 178 / 215 |
| funds record frame:evergreen_nav_frame | 1546 | 451 |  | 34 / 70 |
| capital_commitments record frame:capital_distribution_payments_frame | 1543 | 73 | yes | 82 / 163 |
| allocation job | 1541 | 682 |  | 20 / 42 |
| portfolio_investments record frame:document_19617_row_actions | 1522 | 76 | yes | 7 / 10 |
| investor_kycs record frame:kyc_workflow_frame | 1514 | 621 |  | 31 / 67 |
| investors frame:investor_analytics_frame | 1514 | 1044 |  | 127 / 194 |
| compliance/register frame:agent-chat-320 | 1502 | 348 |  | 21 / 49 |
| aggregate_portfolio_investments | 1502 | 105 | yes | 60 / 79 |
| fund_scenarios | 1491 | 775 |  | 59 / 79 |
| investors filter | 1491 | 180 | yes | 28 / 33 |
| capital_distribution_payments frame:agent-chat-30 | 1469 | 664 |  | 15 / 29 |
| note form | 1454 | 738 |  | 68 / 94 |
| account_entries | 1450 | 102 | yes | 135 / 219 |
| investors filter frame:investor_analytics_frame | 1432 | 524 |  | 28 / 33 |
| investors record frame:investor_kycs_frame | 1430 | 108 | yes | 99 / 161 |
| investors page 2 | 1424 | 143 | yes | 28 / 33 |
| capital_calls frame:agent-chat-320 | 1405 | 388 |  | 10 / 21 |
| funds record frame:capital_calls_frame | 1403 | 86 | yes | 391 / 571 |
| capital_commitments record frame:fund_ratios_frame | 1401 | 89 | yes | 82 / 163 |
| fund fund_ratios frame:fund_ratio_analytics_frame | 1400 | 560 |  | 130 / 217 |
| documents sort frame:document_19684_row_actions | 1391 | 22 | yes | 3 / 5 |
| investor_kycs page 2 | 1390 | 72 | yes | 19 / 20 |
| documents record frame:agent-chat-320 | 1388 | 545 |  | 31 / 67 |
| lp investor_kycs | 1385 | 612 |  | 217 / 263 |
| lp capital_commitments record frame:fund_ratios_frame | 1380 | 631 |  | 178 / 215 |
| account_entries export | 1374 | 682 |  | 23 / 46 |
| documents page 2 | 1368 | 132 | yes | 15 / 18 |
| capital_calls record frame:capital_remittances_frame | 1364 | 160 | yes | 80 / 157 |
| account_entries search frame:agent-chat-30 | 1358 | 392 |  | 3 / 5 |
| capital_distributions record frame:distribution_workflow_frame | 1333 | 606 |  | 54 / 104 |
| capital_remittances filter | 1331 | 250 | yes | 23 / 46 |
| capital_commitments record frame:commitment_workflow_frame | 1326 | 443 |  | 70 / 138 |
| capital_calls filter | 1324 | 84 | yes | 23 / 49 |
| deals frame:deals_analytics_frame | 1317 | 804 |  | 35 / 70 |
| capital_calls sort | 1313 | 88 | yes | 23 / 49 |
| notes frame:agent-chat-320 | 1303 | 436 |  | 28 / 45 |
| lp capital_remittances record frame:remittance_documents_frame | 1292 | 451 |  | 179 / 226 |
| investor_notices frame:agent-chat-320 | 1283 | 804 |  | 31 / 67 |
| events frame:agent-chat-320 | 1280 | 373 |  | 28 / 45 |
| investor_accesses frame:agent-chat-320 | 1273 | 332 |  | 31 / 67 |
| documents sort frame:document_12867_row_actions | 1273 | 42 | yes | 8 / 9 |
| kpis | 1273 | 156 | yes | 60 / 79 |
| documents record frame:access_rights_frame | 1266 | 97 | yes | 31 / 67 |
| approvals frame:agent-chat-320 | 1266 | 491 |  | 28 / 45 |
| portfolio_investments page 2 | 1264 | 98 | yes | 16 / 19 |
| funds record frame:access_rights_frame | 1256 | 108 | yes | 425 / 641 |
| lp capital_commitments record frame:capital_distribution_payments_frame | 1255 | 684 |  | 178 / 215 |
| documents filter frame:document_18218_row_actions | 1254 | 188 |  | 3 / 2 |
| portfolio_investments filter frame:agent-chat-30 | 1251 | 30 |  | 2 / 1 |
| fund_ratios | 1249 | 502 | yes | 105 / 175 |
| reports frame:agent-chat-320 | 1247 | 642 |  | 28 / 45 |
| task form | 1245 | 1175 |  | 68 / 94 |
| investment_instruments | 1245 | 66 | yes | 60 / 79 |
| import_uploads frame:agent-chat-320 | 1244 | 308 |  | 28 / 45 |
| deals record frame:access_rights_frame | 1239 | 73 | yes | 35 / 70 |
| investors frame:agent-chat-30 | 1232 | 310 |  | 2 / 2 |
| investment_opportunities frame:agent-chat-320 | 1215 | 455 |  | 35 / 70 |
| funds record frame:custom_notifications_frame | 1211 | 79 | yes | 425 / 641 |
| documents page 2 frame:document_12841_row_actions | 1183 | 404 |  | 8 / 9 |
| funds record frame:capital_commitments_frame | 1178 | 99 | yes | 391 / 571 |
| documents frame:document_18219_row_actions | 1176 | 66 |  | 3 / 2 |
| fund capital_commitments frame:commitment_analytics_frame | 1171 | 542 |  | 130 / 217 |
| documents frame:document_12867_row_actions | 1167 | 62 | yes | 8 / 9 |
| expression_of_interests frame:agent-chat-320 | 1165 | 523 |  | 35 / 70 |
| documents frame:document_18218_row_actions | 1164 | 108 |  | 3 / 2 |
| investor notes | 1160 | 125 | yes | 68 / 94 |
| compliance/requests frame:approvals_decided_frame | 1154 | 300 |  | 21 / 49 |
| documents record frame:tasks_frame | 1154 | 70 | yes | 31 / 67 |
| documents page 2 frame:document_13388_row_actions | 1153 | 18 | yes | 3 / 1 |
| capital_commitments sort frame:agent-chat-30 | 1141 | 212 |  | 6 / 6 |
| documents filter frame:document_19678_row_actions | 1137 | 69 | yes | 8 / 9 |
| funds frame:agent-chat-320 | 1132 | 461 |  | 140 / 238 |
| documents filter frame:document_12843_row_actions | 1131 | 152 |  | 8 / 9 |
| capital_distribution_payments filter frame:agent-chat-30 | 1130 | 1351 |  | 6 / 8 |
| kpi_reports record frame:document_19555_row_actions | 1128 | 97 | yes | 5 / 11 |
| investors record frame:capital_commitments_frame | 1124 | 97 | yes | 99 / 161 |
| statement form | 1123 | 723 |  | 10 / 21 |
| note save | 1121 | 1004 |  | 136 / 188 |
| valuations record | 1117 | 760 |  | 60 / 79 |
| lp capital_commitments record frame:task_list | 1112 | 530 |  | 178 / 215 |
| documents page 2 frame:document_13389_row_actions | 1107 | 18 | yes | 3 / 1 |
| capital_remittances search | 1101 | 75 | yes | 23 / 46 |
| capital_remittances frame:agent-chat-30 | 1098 | 683 |  | 10 / 30 |
| account_entries sort | 1093 | 81 | yes | 30 / 44 |
| capital_distribution_payments sort frame:agent-chat-30 | 1092 | 908 |  | 6 / 8 |
| investment_instruments record frame:portfolio_investments_frame | 1089 | 69 | yes | 60 / 79 |
| funds record frame:fund_ratios_frame | 1089 | 204 | yes | 425 / 641 |
| secondary_sales frame:agent-chat-320 | 1086 | 536 |  | 35 / 70 |
| exchange_rates | 1086 | 63 | yes | 105 / 175 |
| investor_kycs record frame:tasks_frame | 1084 | 64 | yes | 31 / 67 |
| capital_distributions record frame:agent-chat-30 | 1081 | 864 |  | 9 / 21 |
| capital_distributions record frame:capital_distribution_payments_frame | 1081 | 99 | yes | 66 / 129 |
| dashboard frame:agent-chat-320 | 1074 | 418 |  | 130 / 217 |
| task save | 1069 | 923 |  | 136 / 188 |
| investors record frame:task_list | 1068 | 115 | yes | 99 / 161 |
| investors sort frame:investor_analytics_frame | 1067 | 524 |  | 28 / 33 |
| lp capital_remittances record frame:tasks_frame | 1061 | 495 |  | 179 / 226 |
| fund capital_distributions frame:distribution_analytics_frame | 1061 | 466 |  | 130 / 217 |
| fund capital_calls frame:call_analytics_frame | 1058 | 558 |  | 130 / 217 |
| documents page 2 frame:document_12839_row_actions | 1054 | 40 | yes | 8 / 9 |
| investors filter frame:agent-chat-30 | 1054 | 506 |  | 2 / 2 |
| lp capital_commitments record frame:fund_units_frame | 1052 | 585 |  | 178 / 215 |
| deals frame:agent-chat-320 | 1051 | 388 |  | 35 / 70 |
| funds record frame:agent-chat-320 | 1051 | 469 |  | 140 / 238 |
| deals record frame:custom_notifications_frame | 1050 | 70 | yes | 35 / 70 |
| investor_kycs page 2 frame:investor_kyc_analytics_frame | 1049 | 309 |  | 19 / 20 |
| lp capital_commitments record frame:tasks_frame | 1039 | 727 |  | 179 / 226 |
| documents page 2 frame:document_12838_row_actions | 1038 | 46 | yes | 8 / 9 |
| documents page 2 frame:document_12813_row_actions | 1035 | 775 |  | 8 / 9 |
| users frame:agent-chat-320 | 1029 | 334 |  | 28 / 45 |
| capital_distribution_payments record frame:tasks_frame | 1028 | 61 | yes | 72 / 142 |
| documents frame:document_19708_row_actions | 1022 | 41 | yes | 11 / 32 |
| allocation form frame:agent-chat-320 | 1019 | 515 |  | 10 / 21 |
| lp capital_remittances record frame:fund_units_frame | 1015 | 302 |  | 179 / 226 |
| custom_notifications frame:agent-chat-320 | 1012 | 385 |  | 28 / 45 |
| investor_kycs filter frame:investor_kyc_analytics_frame | 1005 | 505 |  | 32 / 50 |
| documents filter frame:document_19674_row_actions | 1001 | 49 | yes | 8 / 9 |
| funds record frame:events_calendar | 997 | 124 | yes | 391 / 571 |
| funds record frame:capital_distributions_frame | 987 | 82 | yes | 391 / 571 |
| portfolio_investments record frame:account_entries_frame | 987 | 103 | yes | 60 / 79 |
| compliance/requests frame:agent-chat-320 | 985 | 507 |  | 21 / 49 |
| capital_calls search frame:agent-chat-30 | 984 | 437 |  | 2 / 4 |
| offers frame:agent-chat-320 | 981 | 475 |  | 35 / 70 |
| aggregate_portfolio_investments record frame:agent-chat-320 | 980 | 383 |  | 60 / 79 |
| fund fund_ratios frame:agent-chat-320 | 977 | 445 |  | 130 / 217 |
| deals record frame:reminders_list | 972 | 63 | yes | 35 / 70 |
| fund capital_commitments frame:agent-chat-320 | 964 | 418 |  | 130 / 217 |
| compliance frame:agent-chat-320 | 959 | 371 |  | 21 / 49 |
| folders frame:agent-chat-320 | 956 | 416 |  | 31 / 67 |
| documents frame:document_19678_row_actions | 956 | 73 | yes | 8 / 9 |
| kpi_reports record frame:chat_list | 955 | 457 |  | 60 / 79 |
| capital_calls page 2 frame:agent-chat-30 | 955 | 452 |  | 2 / 4 |
| capital_remittances record frame:tasks_frame | 952 | 51 | yes | 72 / 142 |
| funds record frame:task_list | 950 | 110 | yes | 391 / 571 |
| tasks frame:agent-chat-320 | 947 | 403 |  | 28 / 45 |
| investors record frame:incoming_emails_list | 946 | 99 | yes | 99 / 161 |
| capital_calls record frame:tasks_frame | 946 | 61 | yes | 82 / 163 |
| deals record frame:warehouse_items_frame | 944 | 78 | yes | 35 / 70 |
| investors record frame:tasks_frame | 936 | 71 | yes | 99 / 161 |
| documents filter frame:agent-chat-30 | 936 | 532 |  | 3 / 3 |
| investor_kycs search frame:investor_kyc_analytics_frame | 929 | 654 |  | 32 / 50 |
| capital_remittances record frame:fund_units_frame | 925 | 65 | yes | 72 / 142 |
| statement form frame:agent-chat-320 | 923 | 318 |  | 10 / 21 |
| documents page 2 frame:document_13390_row_actions | 919 | 22 | yes | 3 / 1 |
| investor_kycs record frame:capital_commitments_frame | 919 | 112 | yes | 31 / 67 |
| investor_kycs frame:agent-chat-320 | 919 | 389 |  | 31 / 67 |
| investors record frame:stakeholder_deals_frame | 915 | 60 | yes | 99 / 161 |
| capital_distribution_payments record frame:fund_units_frame | 906 | 64 | yes | 72 / 142 |
| documents sort frame:document_19678_row_actions | 905 | 56 | yes | 8 / 9 |
| investors record frame:documents_tree_frame | 903 | 89 | yes | 99 / 161 |
| investment_instruments frame:agent-chat-320 | 893 | 354 |  | 60 / 79 |
| capital_commitments record frame:incoming_emails_list | 892 | 70 | yes | 82 / 163 |
| account_entries frame:agent-chat-30 | 892 | 328 |  | 20 / 5 |
| documents filter frame:document_12865_row_actions | 891 | 43 | yes | 8 / 9 |
| documents frame:document_19719_row_actions | 890 | 36 | yes | 3 / 11 |
| investor_kycs record frame:agent-chat-320 | 889 | 395 |  | 31 / 67 |
| fund_scenarios frame:agent-chat-320 | 864 | 483 |  | 59 / 79 |
| account_entries sort frame:agent-chat-30 | 857 | 518 |  | 3 / 5 |
| aggregate_portfolio_investments record frame:portfolio_investments_frame | 854 | 104 | yes | 60 / 79 |
| capital_calls record frame:allocation_tab | 850 | 1101 |  | 1 / 2 |
| investors frame:agent-chat-320 | 844 | 464 |  | 99 / 161 |
| investors record frame:investor_access_rights_frame | 834 | 91 | yes | 99 / 161 |
| workflow_templates frame:agent-chat-320 | 823 | 369 |  | 28 / 45 |
| investor_kycs frame:investor_kyc_analytics_frame | 823 | 514 |  | 63 / 117 |
| documents sort frame:document_18220_row_actions | 821 | 33 | yes | 3 / 2 |
| fund capital_calls frame:agent-chat-320 | 810 | 373 |  | 130 / 217 |
| investors search frame:agent-chat-30 | 808 | 368 |  | 2 / 2 |
| side_letters frame:agent-chat-320 | 808 | 435 |  | 31 / 67 |
| funds record frame:incoming_emails_list | 804 | 73 | yes | 425 / 641 |
| fund fund_units frame:agent-chat-320 | 801 | 406 |  | 130 / 217 |
| documents frame:document_12842_row_actions | 794 | 405 |  | 8 / 9 |
| capital_commitments filter frame:agent-chat-30 | 793 | 323 |  | 6 / 6 |
| investors record frame:agent-chat-320 | 792 | 603 |  | 99 / 161 |
| capital_remittances record frame:remittance_documents_frame | 790 | 352 |  | 72 / 142 |
| account_entries filter frame:agent-chat-30 | 785 | 393 |  | 3 / 5 |
| investor_kycs search frame:agent-chat-30 | 784 | 244 |  | 1 / 4 |
| documents filter frame:document_12866_row_actions | 779 | 37 | yes | 8 / 9 |
| investors record frame:events_calendar | 777 | 85 | yes | 99 / 161 |
| kpi_reports record frame:document_19542_row_actions | 775 | 100 | yes | 7 / 7 |
| aggregate_portfolio_investments record frame:documents_tree_frame | 775 | 92 | yes | 60 / 79 |
| investment_instruments record frame:tasks_frame | 764 | 57 | yes | 60 / 79 |
| capital_commitments frame:agent-chat-320 | 760 | 436 |  | 10 / 21 |
| capital_calls filter frame:agent-chat-30 | 760 | 286 |  | 2 / 4 |
| capital_commitments record frame:document_4161_row_actions | 759 | 48 | yes | 2 / 4 |
| funds record frame:fund_units_frame | 759 | 111 | yes | 391 / 571 |
| kpi_reports frame:agent-chat-320 | 754 | 413 |  | 60 / 79 |
| documents sort frame:document_12866_row_actions | 752 | 50 | yes | 8 / 9 |
| documents frame:document_12863_row_actions | 751 | 72 | yes | 8 / 9 |
| investor_kycs record frame:incoming_emails_list | 744 | 78 | yes | 31 / 67 |
| valuations frame:agent-chat-320 | 744 | 352 |  | 60 / 79 |
| investors record frame:access_rights_frame | 741 | 89 | yes | 99 / 161 |
| documents sort frame:document_19674_row_actions | 740 | 54 | yes | 8 / 9 |
| documents page 2 frame:document_13431_row_actions | 739 | 28 | yes | 3 / 2 |
| capital_distributions search frame:agent-chat-30 | 739 | 167 |  | 2 / 4 |
| documents filter frame:document_19691_row_actions | 737 | 21 | yes | 2 / 5 |
| portfolio_investments frame:agent-chat-320 | 737 | 739 |  | 60 / 79 |
| kpi_reports record frame:document_19515_row_actions | 736 | 83 | yes | 3 / 7 |
| capital_distribution_payments page 2 frame:agent-chat-30 | 736 | 1095 |  | 6 / 8 |
| fund capital_distributions frame:agent-chat-320 | 735 | 440 |  | 130 / 217 |
| note form frame:agent-chat-320 | 735 | 346 |  | 68 / 94 |
| documents page 2 frame:document_13387_row_actions | 734 | 19 | yes | 3 / 1 |
| aggregate_portfolio_investments frame:agent-chat-320 | 733 | 539 |  | 60 / 79 |
| investor_kycs export | 729 | 381 |  | 21 / 42 |
| lp investor_kycs frame:investor_kyc_analytics_frame | 726 | 323 |  | 217 / 263 |
| documents sort frame:agent-chat-30 | 726 | 218 |  | 3 / 3 |
| kpi_reports record frame:document_19483_row_actions | 723 | 75 | yes | 7 / 5 |
| documents sort frame:document_19675_row_actions | 718 | 68 | yes | 8 / 9 |
| capital_distributions sort frame:agent-chat-30 | 715 | 160 |  | 2 / 4 |
| kpi_reports record frame:document_19497_row_actions | 715 | 62 | yes | 9 / 10 |
| deals record frame:agent-chat-320 | 714 | 546 |  | 35 / 70 |
| investment_instruments record frame:agent-chat-320 | 714 | 395 |  | 60 / 79 |
| documents page 2 frame:document_13496_row_actions | 708 | 28 | yes | 3 / 2 |
| documents filter frame:document_19675_row_actions | 705 | 75 | yes | 8 / 9 |
| capital_commitments page 2 frame:agent-chat-30 | 705 | 430 |  | 6 / 6 |
| documents page 2 frame:document_12805_row_actions | 703 | 69 | yes | 8 / 9 |
| valuations frame:valuations_analytics_frame | 703 | 438 |  | 60 / 79 |
| documents frame:document_17922_row_actions | 701 | 14 | yes | 3 / 1 |
| documents filter frame:document_13498_row_actions | 700 | 15 | yes | 3 / 1 |
| capital_remittances sort frame:agent-chat-30 | 696 | 396 |  | 1 / 9 |
| capital_commitments search frame:agent-chat-30 | 696 | 681 |  | 6 / 6 |
| portfolio_investments record frame:task_list | 690 | 119 | yes | 60 / 79 |
| documents frame:document_19674_row_actions | 688 | 68 | yes | 8 / 9 |
| documents filter frame:document_12863_row_actions | 683 | 30 | yes | 8 / 9 |
| documents frame:agent-chat-320 | 680 | 415 |  | 31 / 67 |
| kpi_reports record frame:document_19513_row_actions | 679 | 91 | yes | 3 / 7 |
| documents search frame:agent-chat-30 | 676 | 342 |  | 3 / 3 |
| documents sort frame:document_19710_row_actions | 669 | 11 | yes | 3 / 2 |
| ratios form frame:tasks_frame | 666 | 49 | yes | 10 / 21 |
| documents frame:document_18220_row_actions | 660 | 44 | yes | 3 / 2 |
| valuations record frame:agent-chat-320 | 657 | 355 |  | 60 / 79 |
| capital_commitments record frame:document_31_row_actions | 656 | 59 | yes | 2 / 3 |
| kpi_reports record frame:tasks_frame | 654 | 70 | yes | 60 / 79 |
| kpi_reports record frame:task_list | 649 | 96 | yes | 60 / 79 |
| portfolio_investments search frame:agent-chat-30 | 648 | 211 |  | 2 / 1 |
| documents frame:document_19686_row_actions | 644 | 19 | yes | 3 / 5 |
| capital_commitments record frame:document_1067_row_actions | 636 | 71 | yes | 1 / 3 |
| documents frame:document_12865_row_actions | 632 | 61 | yes | 8 / 9 |
| documents frame:agent-chat-30 | 631 | 271 |  | 3 / 3 |
| documents filter frame:document_19681_row_actions | 623 | 71 | yes | 8 / 9 |
| investor notes frame:agent-chat-320 | 620 | 289 |  | 68 / 94 |
| documents filter frame:document_18219_row_actions | 617 | 1219 |  | 3 / 2 |
| portfolio_investments record frame:agent-chat-320 | 615 | 564 |  | 60 / 79 |
| documents filter frame:document_13501_row_actions | 613 | 12 | yes | 3 / 1 |
| kpi_reports record frame:document_19557_row_actions | 612 | 88 | yes | 5 / 11 |
| investors sort frame:agent-chat-30 | 608 | 313 |  | 2 / 2 |
| investors record frame:fund_units_frame | 607 | 88 | yes | 99 / 161 |
| ratios form frame:agent-chat-320 | 604 | 296 |  | 10 / 21 |
| financial_statements | 601 | 466 |  | 105 / 175 |
| capital_commitments record frame:document_7968_row_actions | 600 | 84 | yes | 1 / 3 |
| documents frame:document_12843_row_actions | 599 | 347 |  | 8 / 9 |
| capital_remittances page 2 frame:agent-chat-30 | 598 | 641 |  | 1 / 9 |
| documents frame:document_19696_row_actions | 595 | 25 | yes | 2 / 5 |
| investor_kycs frame:agent-chat-30 | 594 | 578 |  | 1 / 4 |
| kpi_reports record frame:document_19527_row_actions | 588 | 52 | yes | 11 / 11 |
| documents page 2 frame:document_13391_row_actions | 585 | 19 | yes | 3 / 1 |
| documents sort frame:document_18219_row_actions | 584 | 138 |  | 3 / 2 |
| documents sort frame:document_12865_row_actions | 582 | 49 | yes | 8 / 9 |
| documents frame:document_19705_row_actions | 581 | 37 | yes | 14 / 28 |
| documents filter frame:document_12867_row_actions | 580 | 43 | yes | 8 / 9 |
| documents frame:document_19704_row_actions | 578 | 29 | yes | 17 / 11 |
| investors record frame:reminders_list | 577 | 76 | yes | 99 / 161 |
| capital_calls record frame:agent-chat-320 | 576 | 445 |  | 10 / 21 |
| task form frame:agent-chat-320 | 575 | 506 |  | 68 / 94 |
| kpis frame:agent-chat-320 | 571 | 545 |  | 60 / 79 |
| kpi_reports record frame:access_rights_frame | 566 | 95 | yes | 60 / 79 |
| kpi_reports record frame:document_19496_row_actions | 563 | 46 | yes | 9 / 10 |
| capital_commitments record frame:document_674_row_actions | 562 | 86 | yes | 2 / 4 |
| documents frame:document_19701_row_actions | 560 | 38 | yes | 20 / 14 |
| documents frame:document_13499_row_actions | 558 | 13 | yes | 3 / 1 |
| documents sort frame:document_12863_row_actions | 552 | 66 | yes | 8 / 9 |
| documents frame:document_13528_row_actions | 552 | 14 | yes | 3 / 1 |
| aggregate_portfolio_investments record frame:tasks_frame | 550 | 77 | yes | 60 / 79 |
| documents frame:document_19706_row_actions | 542 | 19 | yes | 1 / 5 |
| kpi_reports record frame:document_19540_row_actions | 540 | 90 | yes | 7 / 7 |
| capital_commitments record frame:document_7970_row_actions | 532 | 55 | yes | 1 / 3 |
| documents page 2 frame:document_12836_row_actions | 527 | 34 | yes | 8 / 9 |
| documents page 2 frame:agent-chat-30 | 525 | 310 |  | 3 / 3 |
| capital_distributions filter frame:agent-chat-30 | 520 | 308 |  | 2 / 4 |
| kpi_reports record frame:document_19541_row_actions | 518 | 104 | yes | 7 / 7 |
| statement form frame:tasks_frame | 514 | 29 | yes | 10 / 21 |
| documents filter frame:document_13528_row_actions | 512 | 31 | yes | 3 / 2 |
| documents frame:document_19675_row_actions | 506 | 63 | yes | 8 / 9 |
| portfolio_investments record frame:tasks_frame | 503 | 85 | yes | 60 / 79 |
| documents frame:document_19702_row_actions | 489 | 33 | yes | 18 / 23 |
| capital_commitments record frame:document_7508_row_actions | 487 | 22 | yes | 1 / 2 |
| documents frame:document_19718_row_actions | 484 | 26 | yes | 4 / 10 |
| portfolio_investments record frame:document_19620_row_actions | 483 | 162 | yes | 6 / 11 |
| capital_commitments record frame:document_7565_row_actions | 483 | 42 | yes | 1 / 3 |
| valuations record frame:tasks_frame | 476 | 52 | yes | 60 / 79 |
| documents page 2 frame:document_12812_row_actions | 475 | 55 | yes | 8 / 9 |
| capital_commitments record frame:document_4159_row_actions | 474 | 16 | yes | 1 / 1 |
| documents filter frame:document_13527_row_actions | 472 | 10 | yes | 3 / 1 |
| capital_calls sort frame:agent-chat-30 | 466 | 206 |  | 2 / 4 |
| documents page 2 frame:document_12809_row_actions | 466 | 52 | yes | 8 / 9 |
| investor_kycs filter frame:agent-chat-30 | 465 | 509 |  | 1 / 4 |
| portfolio_investments record frame:document_19619_row_actions | 465 | 37 | yes | 6 / 10 |
| investor_kycs page 2 frame:agent-chat-30 | 464 | 276 |  | 1 / 4 |
| portfolio_investments record frame:document_19622_row_actions | 463 | 70 | yes | 10 / 5 |
| documents filter frame:document_17922_row_actions | 454 | 40 | yes | 3 / 2 |
| capital_remittances filter frame:agent-chat-30 | 452 | 434 |  | 1 / 9 |
| kpi_reports record frame:document_19556_row_actions | 444 | 106 | yes | 5 / 11 |
| documents sort frame:document_19686_row_actions | 443 | 44 | yes | 3 / 5 |
| capital_commitments record frame:document_7843_row_actions | 439 | 19 | yes | 1 / 2 |
| kpi_reports record frame:agent-chat-320 | 436 | 376 |  | 60 / 79 |
| capital_commitments record frame:document_7969_row_actions | 432 | 56 | yes | 1 / 3 |
| kpi_reports record frame:document_19570_row_actions | 432 | 31 | yes | 3 / 8 |
| documents frame:document_13527_row_actions | 422 | 14 | yes | 3 / 1 |
| kpi_reports record frame:document_19525_row_actions | 415 | 72 | yes | 11 / 11 |
| documents filter frame:document_13500_row_actions | 412 | 11 | yes | 3 / 1 |
| documents sort frame:document_18217_row_actions | 411 | 114 |  | 3 / 2 |
| documents filter frame:document_13499_row_actions | 408 | 9 | yes | 3 / 1 |
| capital_remittances search frame:agent-chat-30 | 408 | 606 |  | 1 / 9 |
| portfolio_investments sort frame:agent-chat-30 | 407 | 752 |  | 2 / 1 |
| documents sort frame:document_19706_row_actions | 396 | 28 | yes | 1 / 5 |
| kpi_reports record frame:document_19526_row_actions | 395 | 45 | yes | 11 / 11 |
| portfolio_investments record frame:document_19621_row_actions | 385 | 57 | yes | 5 / 6 |
| documents frame:document_19700_row_actions | 383 | 18 | yes | 2 / 5 |
| capital_commitments record frame:document_33_row_actions | 381 | 37 | yes | 1 / 3 |
| documents frame:document_19703_row_actions | 377 | 23 | yes | 1 / 5 |
| documents frame:document_19709_row_actions | 377 | 55 | yes | 10 / 32 |
| capital_commitments record frame:document_7971_row_actions | 371 | 47 | yes | 1 / 3 |
| documents frame:document_12866_row_actions | 369 | 63 | yes | 8 / 9 |
| capital_commitments record frame:document_4230_row_actions | 367 | 77 | yes | 1 / 3 |
| kpi_reports record frame:document_19485_row_actions | 353 | 80 | yes | 7 / 5 |
| portfolio_investments page 2 frame:agent-chat-30 | 352 | 290 |  | 2 / 1 |
| documents sort frame:document_19703_row_actions | 346 | 33 | yes | 1 / 5 |
| documents frame:document_13500_row_actions | 346 | 13 | yes | 3 / 1 |
| documents frame:document_18217_row_actions | 345 | 94 |  | 3 / 2 |
| portfolio_investments record frame:document_19624_row_actions | 341 | 35 | yes | 2 / 5 |
| documents frame:document_19715_row_actions | 341 | 20 | yes | 1 / 5 |
| documents page 2 frame:document_12820_row_actions | 341 | 36 | yes | 8 / 9 |
| capital_distribution_payments record frame:document_7448_row_actions | 337 | 25 | yes | 4 / 1 |
| capital_commitments record frame:document_4158_row_actions | 336 | 71 | yes | 1 / 3 |
| documents page 2 frame:document_13386_row_actions | 335 | 221 |  | 3 / 1 |
| documents filter frame:document_13497_row_actions | 333 | 11 | yes | 3 / 1 |
| investors page 2 frame:agent-chat-30 | 332 | 479 |  | 2 / 2 |
| capital_commitments record frame:document_12748_row_actions | 328 | 15 | yes | 1 / 1 |
| kpi_reports record frame:document_19572_row_actions | 320 | 38 | yes | 3 / 8 |
| portfolio_investments record frame:document_19618_row_actions | 313 | 73 | yes | 5 / 8 |
| kpi_reports record frame:document_19484_row_actions | 311 | 51 | yes | 7 / 5 |
| documents page 2 frame:document_13498_row_actions | 311 | 22 | yes | 3 / 2 |
| documents frame:document_19691_row_actions | 306 | 22 | yes | 2 / 5 |
| documents sort frame:document_13501_row_actions | 302 | 17 | yes | 3 / 1 |
| documents frame:document_13501_row_actions | 297 | 13 | yes | 3 / 1 |
| capital_commitments record frame:document_4395_row_actions | 293 | 80 | yes | 1 / 3 |
| kpi_reports record frame:document_19495_row_actions | 290 | 59 | yes | 9 / 10 |
| documents sort frame:document_13499_row_actions | 286 | 15 | yes | 3 / 1 |
| capital_commitments record frame:document_32_row_actions | 279 | 16 | yes | 1 / 4 |
| portfolio_investments frame:agent-chat-30 | 276 | 420 |  | 2 / 1 |
| documents page 2 frame:document_13497_row_actions | 276 | 26 | yes | 3 / 2 |
| documents filter frame:document_19686_row_actions | 275 | 23 | yes | 3 / 5 |
| kpi_reports record frame:document_19514_row_actions | 270 | 73 | yes | 3 / 7 |
| capital_commitments record frame:document_7847_row_actions | 269 | 79 | yes | 1 / 3 |
| kpi_reports record frame:document_19512_row_actions | 265 | 26 | yes | 7 / 7 |
| capital_commitments record frame:document_7973_row_actions | 263 | 73 | yes | 1 / 3 |
| documents sort frame:document_19700_row_actions | 260 | 29 | yes | 2 / 5 |
| capital_commitments record frame:document_1759_row_actions | 259 | 41 | yes | 1 / 3 |
| capital_commitments record frame:document_5403_row_actions | 254 | 46 | yes | 2 / 4 |
| portfolio_investments record frame:document_19623_row_actions | 249 | 64 | yes | 7 / 9 |
| documents sort frame:document_17922_row_actions | 248 | 12 | yes | 3 / 1 |
| documents filter frame:document_19700_row_actions | 241 | 17 | yes | 2 / 5 |
| kpi_reports record frame:document_19571_row_actions | 238 | 43 | yes | 3 / 8 |
| capital_commitments record frame:document_5402_row_actions | 236 | 51 | yes | 2 / 4 |
| documents filter frame:document_19696_row_actions | 235 | 14 | yes | 2 / 5 |
| documents sort frame:document_13528_row_actions | 233 | 18 | yes | 3 / 1 |
| documents frame:document_19684_row_actions | 232 | 20 | yes | 3 / 5 |
| capital_commitments record frame:document_4799_row_actions | 228 | 73 | yes | 1 / 3 |
| documents filter frame:document_19711_row_actions | 224 | 16 | yes | 2 / 3 |
| kpi_reports record frame:document_19481_row_actions | 220 | 86 | yes | 4 / 4 |
| documents filter frame:document_19684_row_actions | 214 | 25 | yes | 3 / 5 |
| kpi_reports record frame:document_19482_row_actions | 211 | 50 | yes | 4 / 4 |
| documents sort frame:document_13500_row_actions | 209 | 16 | yes | 3 / 1 |
| capital_commitments record frame:document_2012_row_actions | 207 | 73 | yes | 1 / 3 |
| kpi_reports record frame:document_19480_row_actions | 205 | 79 | yes | 4 / 4 |
| documents sort frame:document_18218_row_actions | 197 | 70 |  | 3 / 2 |
| capital_commitments record frame:document_3306_row_actions | 194 | 70 | yes | 1 / 3 |
| documents filter frame:document_19706_row_actions | 188 | 17 | yes | 1 / 5 |
| capital_commitments record frame:document_7972_row_actions | 188 | 47 | yes | 1 / 3 |
| capital_commitments record frame:document_3204_row_actions | 183 | 67 | yes | 1 / 3 |
| documents filter frame:document_19715_row_actions | 182 | 19 | yes | 1 / 5 |
| kpi_reports record frame:document_19511_row_actions | 176 | 25 | yes | 7 / 7 |
| capital_commitments record frame:document_6445_row_actions | 171 | 84 | yes | 1 / 3 |
| documents filter frame:document_19703_row_actions | 171 | 17 | yes | 1 / 5 |
| capital_commitments record frame:document_19630_row_actions | 162 | 18 | yes | 1 / 3 |
| documents sort frame:document_19715_row_actions | 162 | 28 | yes | 1 / 5 |
| documents filter frame:document_19712_row_actions | 161 | 18 | yes | 2 / 3 |
| capital_commitments record frame:document_7829_row_actions | 160 | 52 | yes | 1 / 3 |
| documents sort frame:document_19696_row_actions | 160 | 70 | yes | 2 / 5 |
| documents sort frame:document_19691_row_actions | 153 | 22 | yes | 2 / 5 |
| capital_commitments record frame:document_7819_row_actions | 148 | 49 | yes | 1 / 3 |
| kpi_reports record frame:document_19510_row_actions | 139 | 28 | yes | 7 / 7 |
| documents sort frame:document_13527_row_actions | 133 | 14 | yes | 3 / 1 |
| capital_commitments record frame:document_7822_row_actions | 125 | 29 | yes | 1 / 3 |
| documents sort frame:document_19716_row_actions | 113 | 14 | yes | 2 / 3 |
| capital_commitments record frame:document_7578_row_actions | 108 | 44 | yes | 1 / 3 |
| documents sort frame:document_19712_row_actions | 107 | 14 | yes | 2 / 3 |
| capital_commitments record frame:document_7579_row_actions | 106 | 62 | yes | 1 / 3 |
| capital_commitments record frame:document_19631_row_actions | 106 | 65 | yes | 1 / 1 |
| kpi_reports record frame:document_19587_row_actions | 105 | 47 | yes | 4 / 9 |
| capital_commitments record frame:document_7824_row_actions | 103 | 41 | yes | 1 / 3 |
| documents page 2 frame:document_19687_row_actions | 102 | 43 | yes | 2 / 3 |
| capital_commitments record frame:document_7813_row_actions | 100 | 72 | yes | 1 / 3 |
| documents page 2 frame:document_13435_row_actions | 96 | 27 | yes | 3 / 3 |
| capital_commitments record frame:document_7826_row_actions | 96 | 58 | yes | 1 / 3 |
| documents page 2 frame:document_19690_row_actions | 94 | 23 | yes | 1 / 3 |
| capital_commitments record frame:document_7815_row_actions | 92 | 40 | yes | 1 / 3 |
| capital_commitments record frame:document_7828_row_actions | 92 | 74 | yes | 1 / 3 |
| capital_commitments record frame:document_7577_row_actions | 92 | 72 | yes | 1 / 3 |
| documents filter frame:document_19717_row_actions | 90 | 14 | yes | 1 / 3 |
| kpi_reports record frame:document_19586_row_actions | 84 | 41 | yes | 4 / 9 |
| documents page 2 frame:document_19685_row_actions | 82 | 25 | yes | 3 / 3 |
| documents page 2 frame:document_13434_row_actions | 82 | 252 |  | 3 / 2 |
| documents frame:document_19710_row_actions | 79 | 13 | yes | 2 / 3 |
| investor_kycs sort frame:agent-chat-30 | 75 | 232 |  | 1 / 4 |
| documents filter frame:document_19716_row_actions | 71 | 14 | yes | 1 / 3 |
| documents filter frame:document_19710_row_actions | 69 | 18 | yes | 2 / 2 |
| kpi_reports record frame:document_19585_row_actions | 68 | 45 | yes | 4 / 9 |
| documents frame:document_19711_row_actions | 58 | 14 | yes | 2 / 3 |
| documents frame:document_19712_row_actions | 56 | 12 | yes | 2 / 3 |
| documents sort frame:document_19711_row_actions | 52 | 16 | yes | 2 / 3 |
| capital_commitments record frame:document_7817_row_actions | 47 | 59 | yes | 1 / 3 |
| documents frame:document_19717_row_actions | 25 | 12 | yes | 1 / 3 |
| documents frame:document_19716_row_actions | 22 | 14 | yes | 1 / 3 |
| documents sort frame:document_19717_row_actions | 21 | 12 | yes | 1 / 3 |
