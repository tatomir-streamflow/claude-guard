# Global rules

## Never read env files or secret stores

**NEVER** read env files or anything that looks like a secret store. This applies to **every** repository and **every** session. There are no exceptions.

Files that fall under this rule:
- Any file named `.env`, `*.env`, `env-*.env`, `.env.*`, or otherwise whose contents are shell-style `KEY=VALUE` env vars.
- Files matching `*.pem`, `*.key`, `*secret*`, `*credentials*`, `*token*` (when used as a credential), or anything obviously holding API keys / passwords / private keys.

What "do not read" means concretely:
- Do not call `Read` on these files.
- Do not `cat`, `head`, `tail`, `less`, `grep`, `awk`, `sed`, etc. through their contents.
- Do not pass their paths to any tool that would output their contents.
- When a `grep` or `find` invocation could accidentally include them, exclude them explicitly (e.g. `--exclude='.env*' --exclude='env-*.env' --exclude='*.pem' --exclude='*.key'`).

What I should do instead:
- If I think a config value is the problem, describe what I want to know and ask the user to share the relevant *value* themselves (e.g. "is `DATABASE_URL` pointing at localhost or a remote host?").
- If a tool requires credentials to run, do not try to discover them — ask the user to provide the command or run the tool themselves.

The only narrow exception: if the user *explicitly* says "open this env file" / "show me what's in `.env`" with that specific file as the subject of the instruction. In every other case, do not read.
