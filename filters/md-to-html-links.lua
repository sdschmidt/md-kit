-- HTML output only: rewrite links to local .md files so they point to the
-- rendered .html page. External URLs (http:, https:, mailto: ...) stay as they are.

function Link(el)
  local t = el.target
  if t:find('^%a[%w+.-]*:') then   -- has a scheme, e.g. https: or mailto:
    return el
  end
  t = t:gsub('%.md$', '.html')
  t = t:gsub('%.md#', '.html#')
  el.target = t
  return el
end
