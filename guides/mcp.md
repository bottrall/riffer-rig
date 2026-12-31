# MCP

riffer-rig can give the model the tools of [Model Context Protocol](https://modelcontextprotocol.io) servers, reached over HTTPS or run as a local command over stdio.

## Declaring servers

The bundled `mcp` extension reads servers from `mcp.servers` in either [settings file](/guides/configuration.md), keyed by name:

```json
{
  "mcp": {
    "servers": {
      "docs": { "url": "https://docs.example.com/mcp" },
      "tracker": {
        "url": "https://tracker.example.com/mcp",
        "headers": { "X-Team": "platform" }
      },
      "files": {
        "command": "npx",
        "args": ["-y", "@modelcontextprotocol/server-filesystem", "."],
        "env": { "LOG_LEVEL": "warn" }
      }
    }
  }
}
```

Each server has either a `url` or a `command`:

| Key       | Meaning                                                                    |
| --------- | -------------------------------------------------------------------------- |
| `url`     | the server's address, which must be `https://`                             |
| `headers` | sent with every request to the `url`                                       |
| `command` | the program to run, found on the `PATH` or given as a path                 |
| `args`    | its arguments                                                              |
| `env`     | environment variables to [set for it](#local-servers)                      |
| `auth`    | the [credentials](#secrets) that `headers` or `env` refer to        |
| `defer`   | whether its tools are [deferred](#deferred-tools), `true` by default       |

[Scopes and merging](/guides/configuration.md#scopes-and-merging) covers a server declared in both files. An entry with neither a `url` nor a `command`, or with both, stops the whole `mcp` extension from loading, and the session reports it.

## Local servers

A server with a `command` starts with the session, in the session's working directory, and stops when the session ends. It must answer within 30 seconds.

It doesn't inherit your whole environment: only `HOME`, `LOGNAME`, `PATH`, `SHELL`, `TERM`, `USER`, `GEM_HOME` and `GEM_PATH`, plus what `env` sets. Pass it anything else it needs, such as a token, through `env`.

A `command` in a project's `settings.json` can run anything, so riffer-rig asks before using it, as it does for a project `rig.rb`: the [same answers](/guides/extensions.md#the-rigrb-files) apply, and any change to the settings file asks again. Until you say yes, the project's servers with a `command` are left out and the rest of the file still applies.

## Secrets

Keep tokens out of `settings.json`: declare an `auth` block naming the environment variables that hold each credential, and reference the fields from the headers, or from the `env` of a server with a `command`, as `${field}`:

```json
{
  "mcp": {
    "servers": {
      "kagi": {
        "url": "https://mcp.kagi.com/mcp",
        "auth": { "api_key": "KAGI_API_KEY" },
        "headers": { "Authorization": "Bearer ${api_key}" }
      }
    }
  }
}
```

Each field resolves like a [provider credential](/guides/configuration.md#where-each-value-comes-from), and is stored in `~/.riffer/auth.json` under the server's name. A field may list several variables, tried in order. A `${field}` that names no declared field is an error.

Put a server with a literal secret in your home settings rather than a project file, which is usually committed.

## Tool names

Each server's tools are listed when the session starts and named `<server>__<tool>`, with any character outside `a-z`, `A-Z`, `0-9`, `_` and `-` replaced by `_`: the `search` tool of the `docs` server is `docs__search`.

To keep a server's tools from the model, don't declare the server: the [`--tools` allowlist](/guides/tools.md#identifiers) doesn't apply to them, though it does to [`mcp_search`](#deferred-tools).

## Deferred tools

A server's tools are deferred by default: the model starts with one `mcp_search` tool instead of every server tool, so a session with large servers doesn't send all their schemas with every request. The system message names the servers that defer, so the model knows to search for their tools. The model searches with words for what it needs, and `mcp_search` loads the tools that best match. A loaded tool stays loaded for the rest of the session, including after a [reload](/guides/reloading.md) and when the session is resumed.

To give a small server's tools to the model from the start, set `defer` to `false`:

```json
{
  "mcp": {
    "servers": {
      "docs": { "url": "https://docs.example.com/mcp", "defer": false }
    }
  }
}
```

The model calls a loaded tool through a `riffer_gateway` tool on every provider, which keeps the tool list the same for the whole session so the provider's prompt cache holds. [Hooks and events](/guides/events.md#tool-call-events) see the loaded tool's own name.

`mcp_search` is an ordinary tool, so a [`--tools` allowlist](/guides/tools.md#identifiers) that leaves it out leaves deferred tools out of reach: name `mcp_search` in the allowlist, or set `defer` to `false`.

## When a server fails

A server whose URL isn't `https://`, whose command can't start or doesn't answer in time, whose tools can't be listed, or whose credential can't be resolved when riffer can't ask (headless) is [reported](/guides/troubleshooting.md), and the session runs without its tools. A tool call that fails on the server comes back to the model as a tool error.

## Reloading

On a [reload](/guides/reloading.md):

| Server            | Its tools                                   | Its process, if it has a `command` |
| ----------------- | ------------------------------------------- | ---------------------------------- |
| declared the same | kept as listed                              | keeps running                      |
| changed           | listed again                                | started again                      |
| removed           | dropped, including any the model had loaded | stopped                            |

## Limits

- **No plain `http://`.** A server is reached over HTTPS or run as a local command.
- **No session handshake over HTTPS.** Each request is sent on its own, without MCP's `initialize`, so a server that requires a session before `tools/list` can't be used.

Extensions can declare servers in Ruby with [`rig.mcp`](/guides/extensions.md#the-rigmcp-seam).
