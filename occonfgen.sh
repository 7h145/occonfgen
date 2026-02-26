#!/bin/bash
# vim:et:ai:sw=2:tw=0:ft=bash
#
# somescript.sh - star-crossed by design
# copyright 2026 <github.attic@typedef.net>, CC BY 4.0

#set -vx; set -o functrace
set -o pipefail

IAM="${0##*/}"; MYDIR="$(realpath -e "${0%/*}")"

# load the function library
LIBPATH="${MYDIR}:${MYDIR}/lib:/usr/local/lib"
PATH="${LIBPATH}:${PATH}"
source libocjson-1.sh || exit 127
PATH="${PATH#"${LIBPATH}:"}"

usage() {
  echo "${IAM} -p PROVIDER -b BASEURL -a APIKEY [-n PROVIDERNAME]"
}

help() {
  usage; echo; cat << EOF
Generate a new or update an existing https://opencode.ai/ 'opencode.json'
configuration file for a given API provider.

OPTIONs:
  -p|--provider PROVIDER	mandatory: a unique ID for this provider
  -b|--baseurl BASEURL		mandatory: the API base URL of this provider
  -a|--apikey APIKEY		mandatory: an API key for this provider
  -n|--name PROVIDERNAME	optional: a display name for this provider
  -h|--help			print this help, then exit

Each option can be set via environment variable, \$APIKEY, \$BASEURL,
\$PROVIDER, and \$PROVIDERNAME, respectivly.

An existing 'opencode.json' configuration file is read either from stdin
or from \$XDG_CONFIG_HOME/opencode/opencode.json.  The generated file is
printed to stdout.

Example usage: setup environment, run ${IAM}, install the generated
'opencode.json' configuration file in \$XDG_CONFIG_HOME/opencode:

  export PROVIDER='openrouter.ai'
  export BASEURL='https://openrouter.ai/api/v1'
  export APIKEY='sk-mysecretopenrouterapikey'
  export PROVIDERNAME='OpenRouter'

  ${IAM} |tee generated_opencode.json
  install -vbCDm600 generated_opencode.json ~/.config/opencode/opencode.json

Reminder: Be careful with the output, it will contain your API key.

EOF
}

case "${1}" in '-h'|'--help') help; exit ;; esac

unset ARGV
eval "$(libocjson.getopt "${@}")"

# unrecognized arguments
#[[ -v ARGV ]] && { usage; exit; }

_need() {
  echo "${IAM}: need \$${1} environment or '${2}' ${1} parameter" >&2
  usage; exit 1
}

[[ -v PROVIDER ]] || _need 'PROVIDER' '-p'
[[ -v BASEURL ]] || _need 'BASEURL' '-b'
[[ -v APIKEY ]] || _need 'APIKEY' '-a'
[[ -v PROVIDERNAME ]] || PROVIDERNAME="${PROVIDER}"

XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-"${HOME}/.config"}"
OPENCODEJSON="${XDG_CONFIG_HOME}/opencode/opencode.json"

# read either from stdin of from $OPENCODEJSON if it exists
[[ -t '0' && -r "${OPENCODEJSON}" ]] && exec 0< "${OPENCODEJSON}"

CMDS=(
  'catjson'			# read stdin, convert JSON5 to JSON
  'update_opencodejson'		# basic opencode.json
  'update_opencodejson_models'	# insert models from the provider API
  'update_opencodejson_apikey'	# insert the API key
)

eval "$( IFS='|'; echo "${CMDS[*]}" )"

