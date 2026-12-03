# Requests a signed-in user's browser can send without the page offering them: a forged or repeated form post,
# crafted fields, an action whose button is hidden or disabled. Security and idempotency scenarios need these.
#
# browser_submit builds a real HTML form in the current page (with the page's CSRF token and Rails' _method) and
# submits it in the browser, so the request carries the same session, cookies and token as a real one, and the
# browser then shows the server's answer like any form post. It replaces rack_test's page.driver.submit, which
# Playwright doesn't have and which skipped the browser entirely.
module BrowserRequestHelpers
  # params: a nested hash, flattened to Rails names (user[properties][key]); arrays become name[]
  def browser_submit(method, path, params = {})
    visit "/" unless page.has_css?("meta[name='csrf-token']", visible: :all, wait: 0)
    fields = flatten_form_params(params)
    fields << ["_method", method.to_s] unless %w[get post].include?(method.to_s)
    page.execute_script(<<~JS, path, method.to_s == "get" ? "get" : "post", fields)
      const [action, verb, fields] = arguments;
      const form = document.createElement("form");
      form.method = verb; form.action = action; form.dataset.turbo = "false"; form.style.display = "none";
      const token = document.querySelector("meta[name='csrf-token']");
      const add = (name, value) => { const i = document.createElement("input"); i.type = "hidden"; i.name = name; i.value = value; form.appendChild(i); };
      if (verb === "post" && token) add("authenticity_token", token.content);
      fields.forEach(([name, value]) => add(name, value));
      document.body.appendChild(form);
      document.documentElement.dataset.browserSubmit = "pending";
      form.submit();
    JS
    # wait for the server's answer: the marked page is replaced once the browser has loaded it
    expect(page).to have_no_css("html[data-browser-submit='pending']", visible: :all, wait: 30)
  end

  private

  def flatten_form_params(value, prefix = nil)
    case value
    when Hash
      value.flat_map { |k, v| flatten_form_params(v, prefix ? "#{prefix}[#{k}]" : k.to_s) }
    when Array
      value.flat_map { |v| flatten_form_params(v, "#{prefix}[]") }
    else
      [[prefix, value.to_s]]
    end
  end
end

World(BrowserRequestHelpers)
