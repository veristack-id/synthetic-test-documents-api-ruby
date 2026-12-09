# frozen_string_literal: true

# Generate a synthetic test document: validate -> generate (CHARGED) -> poll -> save preview -> finalize.
# Usage:
#   ruby examples/generate.rb <slug>                          dry run: shows what would be sent and the cost
#   ruby examples/generate.rb <slug> --yes                    generate with sample values
#   ruby examples/generate.rb <slug> --yes --fields f.json    your values (see examples/template.rb)
#   ruby examples/generate.rb <slug> --yes --design 820 --finalize
#   ruby examples/generate.rb <slug> --yes --fields fixed.json --replaces <job_id>   correct a preview
#   ruby examples/generate.rb --finalize-job <job_id>         finalize an earlier job (free)
# Image fields in --fields can name a file ("@signature.png"); it is converted to a data URI.
require_relative "_common"

opts = {}
OptionParser.new do |o|
  o.on("--fields FILE") { |v| opts[:fields] = v }
  o.on("--design ID", Integer) { |v| opts[:design] = v }
  o.on("--replaces JOB") { |v| opts[:replaces] = v }
  o.on("--yes") { opts[:yes] = true }
  o.on("--finalize") { opts[:finalize] = true }
  o.on("--finalize-job JOB") { |v| opts[:finalize_job] = v }
end.parse!

def load_fields(path)
  JSON.parse(File.read(path)).transform_values do |v|
    v.is_a?(String) && v.start_with?("@") ? Veristack.image_data_uri(v[1..]) : v
  end
end

def finalize(vs, job_id)
  res = vs.finalize(job_id)
  FileUtils.mkdir_p(OUT)
  path = File.join(OUT, "#{job_id}-final.jpg")
  File.binwrite(path, vs.download(res["download_url"]))
  puts "Finalized#{res["already"] ? " (already was)" : ""} -> #{path}"
  puts "Download links are temporary; keep your own copy."
end

run do
  vs = client
  FileUtils.mkdir_p(OUT)
  next finalize(vs, opts[:finalize_job]) if opts[:finalize_job]

  slug = ARGV[0] or abort("Usage: ruby examples/generate.rb <slug> [--yes] [--fields f.json] ...")
  template = vs.get_template(slug)
  abort "#{slug} is not available yet (coming soon)." unless template["available"]

  fields = opts[:fields] ? load_fields(opts[:fields]) : Veristack.demo_fields(template)
  # Validate locally first: a rejected request is refunded, but a wrong-but-valid one is not.
  problems = Veristack.validate_fields(template, fields)
  abort "Fix these fields first:\n  #{problems.join("\n  ")}" unless problems.empty?

  bal = vs.balance
  puts "#{template["title"]} | $#{bal["price_per_document_usd"]} per preview | balance $#{bal["balance_usd"]}" \
       "#{bal["unmetered"] ? " (unmetered)" : ""}"
  unless opts[:yes]
    show "Dry run: fields that would be sent", fields
    puts "\nNothing was charged. Add --yes to generate."
    next
  end

  job = vs.generate(slug, fields, design_id: opts[:design], replaces_job_id: opts[:replaces])
  puts "\nJob #{job["job_id"]}#{job["duplicate"] ? " (duplicate of a recent identical request)" : ""} | " \
       "charged $#{job["charged_usd"]} | finalize before #{job["hold_expires"]}"
  last = nil
  done = vs.wait_for_job(job["job_id"]) do |j|
    next if j["status"] == last

    last = j["status"]
    puts "  #{j["status"]}"
  end
  abort "Generation failed: #{done["error"]}" if done["status"] == "error"

  preview = File.join(OUT, "#{job["job_id"]}-preview.jpg")
  File.binwrite(preview, vs.download(done["preview_url"]))
  puts "Watermarked preview -> #{preview}"
  if opts[:finalize]
    finalize(vs, job["job_id"])
  else
    puts "\nCheck the preview, then finalize (free):\n  ruby examples/generate.rb --finalize-job #{job["job_id"]}"
  end
end
