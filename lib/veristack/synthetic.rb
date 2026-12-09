# frozen_string_literal: true

require "time"
require_relative "core"

module Veristack
  # Synthetic document APIs: fictional test documents for QA, watermarked until finalized.
  #
  #   GET    /synthetic/templates                     list templates (country, type, q, page, per_page)
  #   GET    /synthetic/templates/facets              countries and types, with counts
  #   GET    /synthetic/templates/{slug}              a template's form: sections, fields, designs
  #   POST   /synthetic/generate                      start a watermarked preview (CHARGED)
  #   GET    /synthetic/generate/{job_id}             job status: pending -> running -> done | error
  #   POST   /synthetic/generate/{job_id}/finalize    unwatermarked file (free, safe to retry)
  #   GET    /synthetic/balance                       balance, price per document
  #   GET    /synthetic/saved[/{id}[/image]]          your saved documents
  class Client
    # Returns { "data" => [template], "current_page", "last_page", "per_page", "total" }.
    def list_templates(country: nil, type: nil, q: nil, page: nil, per_page: nil)
      request(:get, "/synthetic/templates",
              query: { country: country, type: type, q: q, page: page, per_page: per_page })
    end

    # Every page of list_templates, as one array.
    def all_templates(**filters)
      out = []
      page = 1
      loop do
        res = list_templates(**filters, page: page, per_page: 200)
        out.concat(res["data"])
        return out if page >= res["last_page"]

        page += 1
      end
    end

    # Returns { "countries" => [{ "value", "count" }], "types" => [{ "value", "label", "count" }] }.
    def template_facets
      request(:get, "/synthetic/templates/facets")
    end

    # Returns { "id", "title", "slug", "type", "country", "available", "price_usd", "sections",
    #           "fields", "designs" }.
    def get_template(slug)
      request(:get, "/synthetic/templates/#{seg(slug)}")
    end

    # Starts a watermarked preview. CHARGED on every call, including corrections and duplicates,
    # so validate the fields first (Veristack.validate_fields).
    # Returns { "job_id", "status", "hold_expires", "charged_usd", "duplicate" }.
    def generate(template, fields, design_id: nil, replaces_job_id: nil)
      body = { "template" => template, "fields" => fields }
      body["design_id"] = design_id unless design_id.nil?
      body["replaces_job_id"] = replaces_job_id if replaces_job_id
      request(:post, "/synthetic/generate", json: body)
    end

    # Returns { "job_id", "status", "preview_url", "download_url", "watermarked", "finalized", "error" }.
    def get_job(job_id)
      request(:get, "/synthetic/generate/#{seg(job_id)}")
    end

    # Polls every few seconds (as the docs advise) until the job is done or has failed. The
    # block, when given, is called with every status.
    def wait_for_job(job_id, interval: 4, timeout: 180)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
      loop do
        job = get_job(job_id)
        yield job if block_given?
        return job if %w[done error].include?(job["status"])

        raise "Job #{job_id} still #{job["status"].inspect} after #{timeout}s" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

        sleep interval
      end
    end

    # Returns { "job_id", "download_url", "already" }. The job must be done; finalize before hold_expires.
    def finalize(job_id)
      request(:post, "/synthetic/generate/#{seg(job_id)}/finalize")
    end

    # Returns { "balance_usd", "price_per_document_usd", "documents_affordable", "unmetered" }.
    def balance
      request(:get, "/synthetic/balance")
    end

    # Returns { "data" => [{ "id", "job_id", "template", "template_title", "clean", "created_at",
    #           "expires_at" }], "limit" }.
    def list_saved
      request(:get, "/synthetic/saved")
    end

    def get_saved(saved_id)
      request(:get, "/synthetic/saved/#{Integer(saved_id)}")
    end

    # The saved image (the clean file once finalized), as bytes.
    def saved_image(saved_id)
      download("#{base_url}/synthetic/saved/#{Integer(saved_id)}/image")
    end

    def delete_saved(saved_id)
      request(:delete, "/synthetic/saved/#{Integer(saved_id)}")
    end
  end

  # 1x1 white PNG. The examples use it for required image fields (signature, photo) when you give none.
  PLACEHOLDER_PNG =
    "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII="

  DATA_URI = %r{\Adata:image/(png|jpe?g);base64,}.freeze

  # A field's suggested value: example, default, placeholder, or the first option.
  def self.suggested_value(field)
    %w[example default placeholder].each do |key|
      v = field[key]
      return v.to_s unless v.nil? || v == ""
    end
    opts = field["options"] || []
    opts.empty? ? "" : opts.first["value"].to_s
  end

  # Sample values, enough to generate a test document: text and select fields get their suggested
  # value, required image fields get a placeholder PNG.
  def self.demo_fields(template, all_fields: false)
    out = {}
    (template["fields"] || []).each do |f|
      if f["input"] == "image"
        out[f["name"]] = PLACEHOLDER_PNG if f["required"]
        next
      end
      v = suggested_value(f)
      if v != ""
        out[f["name"]] = v
      elsif f["required"]
        out[f["name"]] = "TEST"
      elsif all_fields
        out[f["name"]] = ""
      end
    end
    out
  end

  # Checks values before generating, because every generate call is charged.
  # Returns a list of problems ([] = ok).
  def self.validate_fields(template, values)
    problems = []
    by_name = (template["fields"] || []).to_h { |f| [f["name"], f] }
    by_name.each do |name, f|
      v = values[name]
      empty = v.nil? || v.to_s.strip.empty?
      problems << "#{name}: required (#{f["label"] || name})" if f["required"] && empty
      next if empty

      opts = f["options"] || []
      if f["input"] == "select" && !opts.empty? && opts.none? { |o| o["value"].to_s == v.to_s }
        problems << "#{name}: must be one of #{opts.map { |o| o["value"] }.join(", ")}"
      end
      problems << "#{name}: must be a data URI (data:image/png;base64,...)" if f["input"] == "image" && !DATA_URI.match?(v.to_s)
    end
    values.each_key { |k| problems << "#{k}: not a field of this template" unless by_name.key?(k) }
    problems
  end

  # Groups the template's fields by section, in the template's section order.
  # Returns [{ "id", "title", "fields" => [...] }].
  def self.fields_by_section(template)
    sections = (template["sections"] || []).map { |s| s.merge("fields" => []) }
    other = { "id" => "_other", "title" => "Other", "fields" => [] }
    (template["fields"] || []).each do |f|
      (sections.find { |s| s["id"] == f["section"] } || other)["fields"] << f
    end
    (sections + [other]).reject { |s| s["fields"].empty? }
  end

  # Reads a PNG or JPEG file as a data URI, for image fields.
  def self.image_data_uri(path)
    mime = File.extname(path).downcase == ".png" ? "image/png" : "image/jpeg"
    "data:#{mime};base64,#{Base64.strict_encode64(File.binread(path))}"
  end
end
