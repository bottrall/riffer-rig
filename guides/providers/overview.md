# Providers

riffer-rig talks to the provider named by the model's prefix: `anthropic/claude-sonnet-4-6` means Anthropic. Each provider needs its credentials, and Amazon Bedrock an SDK gem.

| Provider                            | Field       | Kind                                         | Environment variables              | Stored in                                               |
| ----------------------------------- | ----------- | -------------------------------------------- | ---------------------------------- | ------------------------------------------------------- |
| [`anthropic`](#anthropic)           | `api_key`   | required, secret                             | `ANTHROPIC_API_KEY`                | `~/.riffer/auth.json`                                   |
| [`openai`](#openai)                 | `api_key`   | required, secret                             | `OPENAI_API_KEY`                   | `~/.riffer/auth.json`                                   |
|                                     | `base_url`  | optional                                     | `OPENAI_BASE_URL`                  | `providers.openai` in `~/.riffer/settings.json`         |
| [`gemini`](#gemini)                 | `api_key`   | required, secret                             | `GEMINI_API_KEY`                   | `~/.riffer/auth.json`                                   |
| [`openrouter`](#openrouter)         | `api_key`   | required, secret                             | `OPENROUTER_API_KEY`               | `~/.riffer/auth.json`                                   |
| [`azure`](#azure)                   | `endpoint`  | required                                     | `AZURE_OPENAI_ENDPOINT`            | `providers.azure` in `~/.riffer/settings.json`          |
|                                     | `api_key`   | required, secret                             | `AZURE_OPENAI_API_KEY`             | `~/.riffer/auth.json`                                   |
| [`amazon_bedrock`](#amazon-bedrock) | `region`    | required                                     | `AWS_REGION`, `AWS_DEFAULT_REGION` | `providers.amazon_bedrock` in `~/.riffer/settings.json` |
|                                     | `api_token` | optional, secret                             | `AWS_BEARER_TOKEN_BEDROCK`         | `~/.riffer/auth.json`                                   |
| [`alibaba`](#other-providers)       | `api_key`   | required, secret                             | `DASHSCOPE_API_KEY`                | `~/.riffer/auth.json`                                   |
| [`deepseek`](#other-providers)      | `api_key`   | required, secret                             | `DEEPSEEK_API_KEY`                 | `~/.riffer/auth.json`                                   |
| [`hugging_face`](#other-providers)  | `api_key`   | required, secret                             | `HF_TOKEN`                         | `~/.riffer/auth.json`                                   |
| [`minimax`](#other-providers)       | `api_key`   | required, secret                             | `MINIMAX_API_KEY`                  | `~/.riffer/auth.json`                                   |
| [`mistral`](#other-providers)       | `api_key`   | required, secret                             | `MISTRAL_API_KEY`                  | `~/.riffer/auth.json`                                   |
| [`moonshot`](#other-providers)      | `api_key`   | required, secret                             | `MOONSHOT_API_KEY`                 | `~/.riffer/auth.json`                                   |
| [`ollama`](#other-providers)        | `api_key`   | required, secret                             | `OLLAMA_API_KEY`                   | `~/.riffer/auth.json`                                   |
| [`vercel`](#other-providers)        | `api_key`   | required, secret                             | `AI_GATEWAY_API_KEY`               | `~/.riffer/auth.json`                                   |
| [`xai`](#other-providers)           | `api_key`   | required, secret                             | `XAI_API_KEY`                      | `~/.riffer/auth.json`                                   |
| [`zai`](#other-providers)           | `api_key`   | required, secret                             | `ZAI_API_KEY`                      | `~/.riffer/auth.json`                                   |

Each field resolves in the [order every value follows](/guides/configuration.md#where-each-value-comes-from). Nothing validates a value: a bad key surfaces on the first request, with the provider's own error.

An extension can add a provider of its own ([Custom providers](/guides/providers/custom.md)). A custom provider registered without a setup reads one secret, `<IDENTIFIER>_API_KEY`.

## SDK gems

Installing riffer-rig installs no provider SDK. Each provider's gem is loaded the first time you use the provider:

| Provider                       | Gem                      | Version   |
| ------------------------------ | ------------------------ | --------- |
| `amazon_bedrock`               | `aws-sdk-bedrockruntime` | `~> 1.0`  |
| every other provider above     | none needed              | —         |

When the gem is missing:

| Where riffer runs              | What happens                                                                                   |
| ------------------------------ | ---------------------------------------------------------------------------------------------- |
| terminal, outside Bundler      | it asks `Install the aws-sdk-bedrockruntime gem now?`, and on yes installs and loads it without a restart       |
| under Bundler (`bundle exec`, a Rails app) | it refuses, printing the line to add: `gem 'aws-sdk-bedrockruntime', '~> 1.0'`                    |
| headless, or you answer no     | it stops with the `gem install aws-sdk-bedrockruntime -v '~> 1.0'` line to run (headless exits 2)             |

To skip the question, install the gem yourself or add it to your Gemfile ahead of time. `/model` runs the same check when you switch to a provider whose gem is missing.

## auth.json

`~/.riffer/auth.json` holds secret fields only, one typed entry per provider. It is written with permissions `600`, in a directory with `700`.

```json
{
  "anthropic": { "type": "api_key", "api_key": "sk-ant-…" },
  "amazon_bedrock": { "type": "api_key", "api_token": "…" }
}
```

`"type": "api_key"` is the only type; an entry of any other shape is ignored. A file that does not parse stops `riffer` the way a broken [settings file](/guides/configuration.md) does, and its text never appears in the message, so a broken file never puts a key on screen.

### `$VAR` and `!command` values

A stored secret can name where to find the real one:

```json
{
  "anthropic": { "type": "api_key", "api_key": "$WORK_ANTHROPIC_KEY" },
  "openai": { "type": "api_key", "api_key": "!security find-generic-password -s openai -w" }
}
```

- `$NAME` reads the environment variable `NAME`.
- `!command` runs `command` through the shell and uses its stdout, stripped. This is how a keychain or password manager plugs in.

An unset variable, a failing command or empty output counts as unresolved, so resolution moves on. Only `auth.json` values expand; a value in `settings.json` is always literal, so a settings file never runs a command.

## The `providers` block in settings

Plain fields live in the home `settings.json`, keyed by provider and then by field:

```json
{
  "providers": {
    "azure": { "endpoint": "https://my-resource.openai.azure.com" },
    "amazon_bedrock": { "region": "us-west-2" },
    "openai": { "base_url": "https://proxy.example.com/v1" }
  }
}
```

## /auth

| Command                    | Does                                                                                                                             |
| -------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `/auth`                    | lists every provider with where its secret comes from: `env`, `stored`, `chain` (no secret resolves, and the SDK's own credential chain is configured) or `missing` |
| `/auth <provider>`         | asks again for each required field that does not resolve and stores the answers — how you rotate a key; the session uses them from the next request |
| `/auth remove <provider>`  | deletes the provider's `auth.json` entry and its `providers` block; the running session keeps the credentials it already loaded |

## Provider notes

### Anthropic

Prefix `anthropic/`, for example `anthropic/claude-sonnet-4-6`. Create a key at <https://console.anthropic.com/settings/keys>. Anthropic models always get prompt caching and an [output limit](/guides/configuration.md#max_tokens).

The key is sent as a bearer token, so a short-lived access token, such as one from workload identity federation or the value of `ANTHROPIC_AUTH_TOKEN`, also works when exported as `ANTHROPIC_API_KEY`. Nothing refreshes it: once it expires, requests fail until you export a new one.

### OpenAI

Prefix `openai/`. Create a key at <https://platform.openai.com/api-keys>. Set `base_url` to point the client at an OpenAI-compatible endpoint.

### Gemini

Prefix `gemini/`. Create a key at <https://aistudio.google.com/app/apikey>.

### OpenRouter

Prefix `openrouter/`, followed by OpenRouter's own model id, for example `openrouter/z-ai/glm-5.3-flash`. Create a key at <https://openrouter.ai/keys>.

### Azure

Prefix `azure/`, followed by the name of your deployment. The endpoint and key are on the resource's Keys and Endpoint page in the [Azure portal](https://portal.azure.com). Both are required: the endpoint is stored in [settings](#the-providers-block-in-settings) and the key in [`auth.json`](#authjson).

### Amazon Bedrock

Prefix `amazon_bedrock/`. Bedrock authenticates either through the AWS SDK's own credential chain (environment, shared credentials file, SSO, instance role), which stores nothing in riffer-rig, or with a Bedrock bearer token. The token is never asked for: set `AWS_BEARER_TOKEN_BEDROCK` or store it in `auth.json` as `api_token`. Without one, the credential chain is used and `/auth` reports `chain`. A region set nowhere else falls back to the active profile's region in `~/.aws/config`.

### Other providers

`alibaba/`, `deepseek/`, `hugging_face/`, `minimax/`, `mistral/`, `moonshot/`, `ollama/`, `vercel/`, `xai/` and `zai/` each need only a key. riffer builds them from the vendor's documentation without testing them against the vendor's API, and what each supports differs: riffer's [provider guide](https://riffer.ai/guides/providers/#tier-2-providers) has the table. `ollama/` is Ollama's cloud, not a local server.
