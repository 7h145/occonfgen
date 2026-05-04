# OpenCode config Generator

This is about creating or modifying [OpenCode](https://opencode.ai/) `opencode.json` configuration files.

The OpenCode AI agent is usually able to manage its providers and API keys by itself: either use the [`/connect` command](https://opencode.ai/docs/tui/#connect) or start with [`opencode auth login`](https://opencode.ai/docs/cli/#login).  OpenCode will store its providers in $XDG_CONFIG_HOME/opencode/opencode.json and its credentials in $XDG_DATA_HOME/opencode/auth.json.

This is well and good, but I'm in need of a non-interactive way for users to configure some [custom OpenAI compatible API](https://opencode.ai/docs/providers/#custom-provider) without just overwriting existing configuration.

This is a small [shell script `occonfgen.sh`](https://github.com/7h145/occonfgen/blob/main/occonfgen.sh) which does just that: it either adds or updates a given OpenAI compatible provider in `opencode.json`.  If there is no existing `opencode.json`, it generates a new one.

Have a look at `occonfgen.sh --help`, it's all rather simple:

    export PROVIDER='openrouter.ai'
    export BASEURL='https://openrouter.ai/api/v1'
    export APIKEY='sk-mysecretopenrouterapikey'
    export PROVIDERNAME='OpenRouter'

    ./occonfgen.sh

This will write the updated or newly created `opencode.json` to stdout.  Note that [Openrouter](https://openrouter.ai/) just serves as a stand-in for some custom OpenAI compatible API you might want to configure in this example, OpenRouter is directly supported by OpenCode (i.e. `/connect`).

The `occonfgen.sh` script relies on the [`libocjson-1.sh`](https://github.com/7h145/occonfgen/blob/main/libocjson-1.sh) library which does all the heavy lifting using [jq](https://jqlang.org/) and [curl](https://curl.se/).  The library is arguably the star of the show here and `occonfgen.sh` is just some example code of how you may use the library.

While the `libocjson-1.sh` library supports proper `auth.json` handling, this is not implemented in `occonfgen.sh` for simplicity; the generates `opencode.json` output uses [embedded API keys instead](https://opencode.ai/docs/config/#provider-specific-options).

