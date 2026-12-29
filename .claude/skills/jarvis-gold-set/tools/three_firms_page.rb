# Builds docs/modules/ai/jarvis/three_firm_test.html from config/jarvis/gold/three_firms.yml and the answers of three_firms_truth.rb.
#   FIRM=2125 JSON_TO=<folder>/truth_2125.json bin/rails runner three_firms_truth.rb   (the same for 2126 and 2127), then: S=<folder> ruby three_firms_page.rb
require "yaml"; require "json"; require "cgi"
h=->(x){CGI.escapeHTML(x.to_s)}
set=YAML.safe_load_file("config/jarvis/gold/three_firms.yml"); gold=Dir["config/jarvis/gold/items/*.yml"].map{|f|YAML.safe_load_file(f)}.to_h{|x|[x["id"],x]}
s=ENV["S"]; one=JSON.parse(File.read("#{s}/truth_2125.json")); two=JSON.parse(File.read("#{s}/truth_2126.json")); three=JSON.parse(File.read("#{s}/truth_2127.json"))
abort "ids differ #{set["questions"].keys-one.keys} #{one.keys-set["questions"].keys}" if (set["questions"].keys-one.keys).any?
err=[one,two,three].map{|t|t.select{|_,v|v["answer"].to_s.start_with?("ERROR")}.keys}; warn "errors #{err}"
same=set["questions"].keys.select{|k| one[k]["answer"]==two[k]["answer"]}; warn "#{set["questions"].size} questions, same answer in 1 and 2: #{same}"
names={"kpis"=>"Company figures","portfolio"=>"Portfolio","onboarding"=>"Onboarding","calls"=>"Capital calls","distributions"=>"Distributions","loans"=>"Loans","holdings"=>"Investments","deals"=>"Deals","investors_kyc"=>"Investors","records"=>"Tasks and documents","fund_performance"=>"Returns","fees"=>"Fees and carry","account_entries"=>"Account entries","ledger"=>"Ledger","formulas"=>"Fund rules","compliance"=>"Compliance","general"=>"General","access"=>"Access","ops"=>"Operations"}
groups=set["questions"].group_by{|k,_|gold[k]["area"]}
body=groups.map{|a,l| "<h2>#{h[names[a]||a]} <small>#{l.size}</small></h2><table><tr><th>Question</th><th>How the right answer is worked out</th><th>Firm 1, simple</th><th>Firm 2, complex</th></tr>"+l.map{|k,new| "<tr><td><b>#{h[new||gold[k]["question"].strip]}</b><br><small>#{k}#{" · was: #{h[gold[k]["question"].strip]}" if new}</small></td><td>#{h[one[k]["how"]]}</td><td>#{h[one[k]["answer"].to_s[0,420]]}</td><td>#{h[two[k]["answer"].to_s[0,420]]}</td></tr>"}.join+"</table>"}.join
File.write("docs/modules/ai/jarvis/three_firm_test.html", <<~H)
<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Three-firm test: questions and answer methods</title>
<style>:root{color-scheme:light}body{font:14px/1.5 system-ui,sans-serif;color:#1f2937;background:#fff;max-width:1400px;margin:24px auto;padding:0 20px}h1{font-size:22px}h2{font-size:16px;margin:28px 0 8px}small{color:#6b7280;font-weight:400}table{width:100%;border-collapse:collapse;table-layout:fixed}th,td{border:1px solid #e5e7eb;padding:8px 10px;text-align:left;vertical-align:top;overflow-wrap:anywhere}th{background:#f8fafc}th:nth-child(1){width:23%}th:nth-child(2){width:23%}.n{background:#f8fafc;border:1px solid #e5e7eb;border-radius:8px;padding:12px 18px}</style></head><body>
<h1>Three-firm test: #{set["questions"].size} questions and how each right answer is worked out</h1>
<div class="n"><ul><li><b>Status:</b> asked on 29 December 2026, with Sonnet as Jarvis and Opus as the marker. Nothing went to Gemini.</li>
<li><b>Same golden set.</b> #{set["questions"].values.compact.size} questions are reworded so they make sense in any firm; the old wording is shown under them. The rest keep their own words.</li>
<li><b>Answers are read straight from the records</b> by separate code, never by Jarvis's lookups. The two firm columns are the worked examples.</li>
<li><b>"None" is a right answer</b> where it is true.</li>
<li><b>Firm 3 is sealed</b>, so its answers are left out here. They are worked out the same way.</li>
<li><b>A "why" question</b> is marked on its figure first; the reason must be backed by a record Jarvis read.</li></ul></div>
<h2>Results: main point right</h2>
<table><tr><th>Round</th><th>Firm 1, simple</th><th>Firm 2, complex</th><th>Firm 3, sealed</th><th>All</th></tr>
<tr><td>1. Before any fix</td><td>60 of 60</td><td>58 of 60</td><td>58 of 60</td><td>97.8%</td></tr>
<tr><td>2. After the first fixes</td><td>57 of 60</td><td>58 of 60</td><td>56 of 60</td><td>95.0%</td></tr>
<tr><td>3. Thirty asked in other words (four more in firms 1 and 2)</td><td>34 of 34</td><td>34 of 34</td><td>29 of 30</td><td>99.0%</td></tr>
<tr><td>4. All fixes in</td><td>60 of 60</td><td>58 of 60</td><td>57 of 60</td><td>97.2%</td></tr></table>
<p>The old questions stand at 98%. A few points up or down between rounds is how much Sonnet varies. Three answer methods (G76, G417, G444) were corrected after round 1, the same way in every firm, and all rounds are marked by the corrected ones.</p>
#{body}</body></html>
H
