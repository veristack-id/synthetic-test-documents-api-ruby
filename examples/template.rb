# frozen_string_literal: true

# Show one template's form and write a starter fields file you can edit (free).
# Usage: ruby examples/template.rb <slug>
# Writes out/<slug>.fields.json, ready for:
#   ruby examples/generate.rb <slug> --fields out/<slug>.fields.json
require_relative "_common"

abort "Usage: ruby examples/template.rb <slug>   (find slugs with examples/browse.rb)" if ARGV.empty?

run do
  vs = client
  t = vs.get_template(ARGV[0])
  puts "#{t["title"]}  (#{t["type_label"]}, #{t["country"]})"
  puts "Available: #{t["available"] ? "yes" : "no (coming soon)"} | $#{t["price_usd"]} per preview"
  Veristack.fields_by_section(t).each do |s|
    puts "\n[#{s["title"]}]"
    s["fields"].each do |f|
      extra = []
      extra << "options: #{(f["options"] || []).map { |o| o["value"] }.join(" | ")}" if f["input"] == "select"
      extra << "base64 data URI, or @file.png in a fields file" if f["input"] == "image"
      extra << "format #{f["format"]}" if f["format"]
      example = f["example"] || f["placeholder"]
      extra << "e.g. #{example}" if example && example != ""
      puts format("  %s %-26s %s", f["required"] ? "*" : " ", f["name"], f["label"]) + (extra.empty? ? "" : "  (#{extra.join(" | ")})")
    end
  end
  unless (t["designs"] || []).empty?
    puts "\nDesigns (use --design <id>):"
    t["designs"].each { |d| puts format("  %-6s %s%s", d["id"], d["name"], d["is_default"] ? "  (default)" : "") }
  end
  FileUtils.mkdir_p(OUT)
  path = File.join(OUT, "#{t["slug"]}.fields.json")
  File.write(path, JSON.pretty_generate(Veristack.demo_fields(t, all_fields: true)))
  puts "\n* = required. Starter values written to out/#{t["slug"]}.fields.json. Edit it, then:"
  puts "  ruby examples/generate.rb #{t["slug"]} --fields out/#{t["slug"]}.fields.json"
end
