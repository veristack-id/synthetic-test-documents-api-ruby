# Synthetic test ID document API client for Ruby: generate fake IDs and passports for KYC testing and QA automation

![Ruby 3.0+](https://img.shields.io/badge/ruby-%3E%3D3.0-CC342D?logo=ruby&logoColor=white)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)
[![API docs](https://img.shields.io/badge/docs-veristack.id-155737)](https://veristack.id/docs?utm_source=github&utm_medium=readme&utm_campaign=synthetic-test-documents-api-ruby&utm_content=badge#synthetic)

[![Sign in with GitHub to get a free API key](https://img.shields.io/badge/Free%20API%20key-Sign%20in%20with%20GitHub%20%E2%86%92-155737?style=for-the-badge&logo=github&logoColor=white)](https://veristack.id/api/v1/auth/github?source=gh-synth-rb&next=/account)

**New to Veristack?** [Sign in with GitHub](https://veristack.id/api/v1/auth/github?source=gh-synth-rb&next=/account) and your API key and free starting balance are ready in your account.

Ruby 3.0+ client and runnable scripts for the [Veristack synthetic document generation API](https://veristack.id/apis/synthetic-document-generation?utm_source=github&utm_medium=readme&utm_campaign=synthetic-test-documents-api-ruby&utm_content=intro), built on the standard library (`net/http`, no gems for the client). A local browser demo is included. Browse templates, call `generate` for a clearly fictional, watermarked preview, poll it with `wait_for_job` and `finalize` the file you want. Use it to feed passports, ID cards and driver's licenses into your identity verification flows and test suites without real personal data.

Looking for another language? See [synthetic-test-documents-api-javascript](https://github.com/veristack-ai/synthetic-test-documents-api-javascript), [synthetic-test-documents-api-python](https://github.com/veristack-ai/synthetic-test-documents-api-python) and [synthetic-test-documents-api-go](https://github.com/veristack-ai/synthetic-test-documents-api-go).

**[API reference](https://veristack.id/docs?utm_source=github&utm_medium=readme&utm_campaign=synthetic-test-documents-api-ruby&utm_content=quicklinks#synthetic)** |
**[Try it in the browser](https://veristack.id/playground?utm_source=github&utm_medium=readme&utm_campaign=synthetic-test-documents-api-ruby&utm_content=quicklinks)** |
**[Product page](https://veristack.id/apis/synthetic-document-generation?utm_source=github&utm_medium=readme&utm_campaign=synthetic-test-documents-api-ruby&utm_content=quicklinks)**

| Endpoint | What it does | Cost | Client method |
|---|---|---|---|
| `GET /synthetic/templates` | Lists templates (filters: `country`, `type`, `q`, `page`, `per_page`) | free | `list_templates`, `all_templates` |
| `GET /synthetic/templates/facets` | Countries and types, with counts | free | `template_facets` |
| `GET /synthetic/templates/{slug}` | The template's form: sections, fields, designs | free | `get_template` |
| `POST /synthetic/generate` | Starts a watermarked preview | **charged** | `generate` |
| `GET /synthetic/generate/{job_id}` | Job status: `pending` -> `running` -> `done` / `error` | free | `get_job`, `wait_for_job` |
| `POST /synthetic/generate/{job_id}/finalize` | The unwatermarked file | free | `finalize` |
| `GET /synthetic/balance` | Balance and price per document | free | `balance` |
| `GET / DELETE /synthetic/saved[/{id}[/image]]` | Your saved documents | free | `list_saved`, `get_saved`, `saved_image`, `delete_saved` |

## Setup

Ruby 3.0+. The client needs no gems. Get your API key from your [Veristack account](https://veristack.id/api/v1/auth/github?source=gh-synth-rb&next=/account) (sign in with GitHub), then set it in `.env`.

```bash
cp .env.example .env     # set VERISTACK_API_KEY
bundle install           # only for the browser demo (WEBrick)
```

## Command-line flow

```bash
ruby examples/browse.rb                                   # types, countries, first templates
ruby examples/browse.rb --country Germany --type passport # filter

ruby examples/template.rb ssn                             # the form, plus out/ssn.fields.json to edit

ruby examples/generate.rb ssn                             # dry run: validates and shows what would be sent (free)
ruby examples/generate.rb ssn --yes --fields out/ssn.fields.json  # charged -> out/<job>-preview.jpg
ruby examples/generate.rb --finalize-job <job_id>         # free -> out/<job>-final.jpg
ruby examples/generate.rb ssn --yes --fields fixed.json --replaces <job_id>  # correct a preview (charged)

ruby examples/saved.rb                                    # balance + saved documents
ruby examples/saved.rb --get 12                           # the field values it was generated from
ruby examples/saved.rb --image 12                         # save the image to out/saved-12.jpg
ruby examples/saved.rb --delete 12                        # delete it
```

`generate` only spends money with `--yes`. Before that, it checks your values against the template (required fields, select options, image format), so you don't pay for a mistake.

In a fields file, an image field can name a file, for example `"signature_data": "@sig.png"`. The example turns it into the required `data:image/png;base64,...` URI.

## Browser demo

The demo runs with your own key. If you do not have one yet, you can [get a free API key by signing in with GitHub](https://veristack.id/api/v1/auth/github?source=gh-synth-rb&next=/account).

```bash
bundle exec ruby web/server.rb   # http://localhost:3065
```

- **Templates:** filter by country, type and text, page through results, and hide "coming soon" templates.
- **Studio:** choose a design, fill the form ("Fill sample values" does it for you), confirm the charge, then watch the job and download the watermarked preview and the final file.
- **Saved documents:** thumbnails, the field values each document was generated from, a link to open the image, and a delete button.

The browser only talks to `web/server.rb`, which adds `X-API-Key` and forwards only the synthetic endpoints. The key never reaches the browser.

## Using the client

```ruby
require "veristack"

vs = Veristack::Client.new(ENV.fetch("VERISTACK_API_KEY"))

t = vs.get_template("ssn")
fields = Veristack.demo_fields(t).merge("name" => "Test Person")
problems = Veristack.validate_fields(t, fields)
raise problems.join(", ") unless problems.empty?

job = vs.generate(t["slug"], fields)     # charged
done = vs.wait_for_job(job["job_id"])
if done["status"] == "done"
  fin = vs.finalize(job["job_id"])        # free
  file = vs.download(fin["download_url"]) # bytes
end
```

Errors are `Veristack::Error` exceptions with `status`, `code`, `message` and `request_id`. Images can be a file path, an open IO or a `Veristack::Image.new(bytes, "selfie.jpg")`.

## Rules from the docs

- **Every preview is charged**, including corrections (`replaces_job_id`). If the request is rejected, you are refunded. Finalizing is free.
- Sending the same template, design and fields within 10 minutes returns the existing job with `"duplicate": true`, and that request is **still charged**. After a timeout, poll the job you have before you retry.
- Poll every 3-5 seconds. Most previews finish in under a minute.
- Finalize before `hold_expires`. Finalizing is safe to retry: a repeat call returns the same `download_url` with `"already": true`.
- `preview_url` and `download_url` are temporary, so download the finished file and store it yourself.
- Errors: `402 insufficient_funds`, `404 template_not_found` / `job_not_found`, `422 missing_fields` / `invalid_fields` (the body lists them), `409 job_not_ready` / `hold_released`, `429 rate_limited` (with `retry_after`) / `concurrency_limit`, `503 generation_unavailable` / `finalize_disabled`.

## FAQ

**How do I generate a fake test ID in Ruby?**  
Get a template with `get_template`, fill its fields (`Veristack.demo_fields` gives sample values), validate them with `Veristack.validate_fields`, then call `generate`, wait with `wait_for_job` and `finalize` the result.

**Are the documents real?**  
No. Every document is clearly fictional and watermarked until finalized. It is meant for building and testing identity verification flows without real personal data.

**What does it cost?**  
Every preview is charged, including corrections. Browsing templates, finalizing and managing saved documents are free. The dry run in the generate example costs nothing.

## Learn more

- [Product page](https://veristack.id/apis/synthetic-document-generation?utm_source=github&utm_medium=readme&utm_campaign=synthetic-test-documents-api-ruby&utm_content=learn-more)
- [Guide: Generate synthetic test IDs](https://veristack.id/guides/generate-synthetic-test-ids?utm_source=github&utm_medium=readme&utm_campaign=synthetic-test-documents-api-ruby&utm_content=learn-more)
- [KYC testing use case](https://veristack.id/use-cases/kyc-testing-synthetic-documents?utm_source=github&utm_medium=readme&utm_campaign=synthetic-test-documents-api-ruby&utm_content=learn-more)
- [API reference](https://veristack.id/docs?utm_source=github&utm_medium=readme&utm_campaign=synthetic-test-documents-api-ruby&utm_content=learn-more#synthetic)
- [Pricing](https://veristack.id/pricing?utm_source=github&utm_medium=readme&utm_campaign=synthetic-test-documents-api-ruby&utm_content=learn-more)

## Other Veristack examples

| API | JavaScript | Python | Go | Ruby |
|---|---|---|---|---|
| Face recognition | [JavaScript](https://github.com/veristack-ai/face-recognition-api-javascript) | [Python](https://github.com/veristack-ai/face-recognition-api-python) | [Go](https://github.com/veristack-ai/face-recognition-api-go) | [Ruby](https://github.com/veristack-ai/face-recognition-api-ruby) |
| Face liveness | [JavaScript](https://github.com/veristack-ai/face-liveness-api-javascript) | [Python](https://github.com/veristack-ai/face-liveness-api-python) | [Go](https://github.com/veristack-ai/face-liveness-api-go) | [Ruby](https://github.com/veristack-ai/face-liveness-api-ruby) |
| ID document verification | [JavaScript](https://github.com/veristack-ai/id-document-verification-api-javascript) | [Python](https://github.com/veristack-ai/id-document-verification-api-python) | [Go](https://github.com/veristack-ai/id-document-verification-api-go) | [Ruby](https://github.com/veristack-ai/id-document-verification-api-ruby) |
| Document liveness | [JavaScript](https://github.com/veristack-ai/document-liveness-api-javascript) | [Python](https://github.com/veristack-ai/document-liveness-api-python) | [Go](https://github.com/veristack-ai/document-liveness-api-go) | [Ruby](https://github.com/veristack-ai/document-liveness-api-ruby) |
| Synthetic test documents | [JavaScript](https://github.com/veristack-ai/synthetic-test-documents-api-javascript) | [Python](https://github.com/veristack-ai/synthetic-test-documents-api-python) | [Go](https://github.com/veristack-ai/synthetic-test-documents-api-go) | **this repo** |

## About Veristack

[Veristack](https://veristack.id/?utm_source=github&utm_medium=readme&utm_campaign=synthetic-test-documents-api-ruby&utm_content=about) provides developer APIs for face recognition, face liveness,
ID document verification, document liveness and synthetic test documents, all behind one API key.
Questions or integration help: [veristack.id](https://veristack.id/?utm_source=github&utm_medium=readme&utm_campaign=synthetic-test-documents-api-ruby&utm_content=contact).

Ready to build? [Get your free API key with GitHub](https://veristack.id/api/v1/auth/github?source=gh-synth-rb&next=/account).
