# frozen_string_literal: true

# Browse the template catalog (free).
# Usage: ruby examples/browse.rb [--country Germany] [--type passport] [--q license] [--all]
require_relative "_common"

opts = {}
OptionParser.new do |o|
  o.on("--country C") { |v| opts[:country] = v }
  o.on("--type T") { |v| opts[:type] = v }
  o.on("--q TEXT") { |v| opts[:q] = v }
  o.on("--all") { opts[:all] = true }
end.parse!

run do
  vs = client
  filters = opts.slice(:country, :type, :q)
  if filters.empty?
    facets = vs.template_facets
    puts "Document types:"
    facets["types"].each { |t| puts format("  %4d  %-22s %s", t["count"], t["value"], t["label"]) }
    names = facets["countries"].first(8).map { |c| c["value"] }.join(", ")
    puts "\nCountries: #{facets["countries"].length} (#{names}, ...)"
  end
  templates = opts[:all] ? vs.all_templates(**filters) : vs.list_templates(**filters, per_page: 25)["data"]
  puts "\nTemplates#{opts[:all] ? "" : " (first 25, use --all for every page)"}:"
  templates.each do |t|
    puts format("  %s %-40s %-20s %s", t["available"] ? "+" : "-", t["slug"], t["type_label"], t["country"])
  end
  puts "\n+ available   - coming soon"
  puts "Next: ruby examples/template.rb <slug>"
end
