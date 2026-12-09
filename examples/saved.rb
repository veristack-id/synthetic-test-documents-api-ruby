# frozen_string_literal: true

# Your saved synthetic documents and balance (free).
# Usage:
#   ruby examples/saved.rb                 list + balance
#   ruby examples/saved.rb --get 12        field values it was generated from
#   ruby examples/saved.rb --image 12      save the image to out/saved-12.jpg
#   ruby examples/saved.rb --delete 12
require_relative "_common"

opts = {}
OptionParser.new do |o|
  o.on("--get ID", Integer) { |v| opts[:get] = v }
  o.on("--image ID", Integer) { |v| opts[:image] = v }
  o.on("--delete ID", Integer) { |v| opts[:delete] = v }
end.parse!

run do
  vs = client
  if opts[:get]
    show "GET /synthetic/saved/#{opts[:get]}", vs.get_saved(opts[:get])
  elsif opts[:image]
    FileUtils.mkdir_p(OUT)
    path = File.join(OUT, "saved-#{opts[:image]}.jpg")
    File.binwrite(path, vs.saved_image(opts[:image]))
    puts "Saved to #{path}"
  elsif opts[:delete]
    show "DELETE /synthetic/saved/#{opts[:delete]}", vs.delete_saved(opts[:delete])
  else
    bal = vs.balance
    puts "Balance $#{bal["balance_usd"]} | $#{bal["price_per_document_usd"]}/document | covers #{bal["documents_affordable"]}" \
         "#{bal["unmetered"] ? " | unmetered key" : ""}"
    saved = vs.list_saved
    puts "\nSaved documents (#{saved["data"].length}/#{saved["limit"]}):"
    puts "  none yet. Run examples/generate.rb" if saved["data"].empty?
    saved["data"].each do |d|
      created = d["created_at"].to_s[0, 16].tr("T", " ")
      puts format("  #%-5s %-32s %s  %s  expires %s", d["id"], d["template_title"] || d["template"],
                  d["clean"] ? "final  " : "preview", created, (d["expires_at"] || "-").to_s[0, 10])
    end
  end
end
