# opencode.json's OpenAI-compatible providers, as pi's models.json.
def key:
  if . == null then "none"
  elif test("^\\{env:[A-Za-z_][A-Za-z0-9_]*\\}$") then "!printf %s \"$" + .[5:-1] + "\""
  else gsub("\\$"; "$$") | sub("^!"; "$!") end;
{ providers: (.provider // {} | with_entries(select(.value.options.baseURL) | .value |= {
    baseUrl: .options.baseURL,
    api: "openai-completions",
    apiKey: (.options.apiKey | key),
    # What vLLM does not know.
    compat: { supportsStore: false, supportsDeveloperRole: false, supportsReasoningEffort: false, maxTokensField: "max_tokens" },
    models: (.models // {} | to_entries | map({
      id: (.value.id // .key),
      name: (.value.name // .key),
      input: ((.value.modalities.input // ["text"]) | map(select(. == "text" or . == "image"))),
      contextWindow: (.value.limit.context // 128000),
      maxTokens: (.value.limit.output // 16384),
      samplingParams: (.value.options // {})
    }))
  })) }
