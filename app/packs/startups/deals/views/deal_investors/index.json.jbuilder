# Next tasks are looked up once for every row (DealInvestorNextTasks)
next_tasks = DealInvestorNextTasks.new(@deal_investors)
json.array! @deal_investors do |deal_investor|
  json.partial! "deal_investors/deal_investor", deal_investor:, next_tasks:
end
