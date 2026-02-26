#!/bin/bash
# vim:et:ai:sw=2:tw=0:ft=bash
#
# libocjson-1.sh - bash(1) library encapsulating OpenCode json config
# copyright 2025 <github.attic@typedef.net>, CC BY 4.0

#set -vx; set -o functrace
set -o pipefail

IAM="${IAM:-${0##*/}}"

libocjson.version() {
  local VERSION x
  read -r VERSION x < <(sha1sum "${0}") # take that semver!
  [ -n "${VERSION}" ] && echo "${IAM} version ${VERSION}"
}

libocjson.serialize() {
  local ARGV; for ARGV in "${@}"; do
    declare -n ARRAY="${ARGV}"
    (( "${#ARRAY[@]}" > 0 )) && printf '%s\n' "${ARRAY[@]}"
  done
}

libocjson.getopt() {
  # Parse common options, return `eval`-able `declare`-s.

  _valid() {
    local LC_CTYPE='C' # reliable character classes

    declare -A RE=(
      ['APIKEY']='^[[:alnum:]./_-]+$'
      ['BASEURL']='^https?://[[:alnum:]%./_-]+$'
      ['PROVIDER']='^[[:alnum:] ./_()@-]+$'
      ['PROVIDERNAME']='^[[:alnum:] ./_()@-]+$'
    )

    [[ -n "${3}" ]] || {
      printf '%s: %s: missing parameter %s\n' \
        "${IAM}" "${2}" "${1}" >&2
      return 1
    }

    [[ "${3}" =~ ${RE[${1:?}]} ]] || {
      printf "%s: %s '%s': invalid value for parameter %s\n" \
        "${IAM}" "${2}" "${3}" "${1}" >&2
      return 1
    }
  }

  while (( "${#}" > 0 )); do case "${1}" in
    '-k'|'-a'|'--key'|'--apikey')
      _valid 'APIKEY' "${@:1:2}" && { APIKEY="${2}"; shift; } ;;
    '-b'|'-u'|'--url'|'--baseurl')
      _valid 'BASEURL' "${@:1:2}" && { BASEURL="${2}"; shift; } ;;
    '-p'|'--provider')
      _valid 'PROVIDER' "${@:1:2}" && { PROVIDER="${2}"; shift; } ;;
    '-n'|'--name'|'--providername')
      _valid 'PROVIDERNAME' "${@:1:2}" && { PROVIDERNAME="${2}"; shift; } ;;
    *) ARGV+=( "${1}" ) ;;
  esac; shift; done

  unset -f _valid

  declare -a VARS=( APIKEY BASEURL PROVIDER PROVIDERNAME ARGV )
  local VAR; for VAR in "${VARS[@]}"; do
    [[ -v "${VAR}" ]] && declare -p "${VAR}"
  done
}

libocjson.get_models() {
  # curl(1) the OpenAI compatible API endpoint $BASEURL/models using
  # the API key $APIKEY for authorization.

  eval "$(libocjson.getopt "${@}")"
  local BASEURL="${BASEURL:?${FUNCNAME}() need '-b' BASEURL}"
  local APIKEY="${APIKEY:?${FUNCNAME}() need '-k' APIKEY}"

  declare -a CURLARGV=(
    '--silent'			# be silent
    '--show-error'		# but show errors on failure
    '--location'		# follow redirects
    '--max-time' '5'	# timeout in seconds
    #'--insecure'		# don't verify TLS certificates

    '-H' "Authorization: Bearer ${APIKEY}"
    "${BASEURL%/}/models"
  )

  # Messy curl(1)/jq(1) error handling.  Might work sometimes.
  local OUTPUT HASDATA
  OUTPUT="$(curl "${CURLARGV[@]}")" || return 1
  [[ -n "${OUTPUT}" ]] || return 1
  HASDATA="$(jq 'has("data")' <<<"${OUTPUT}")" || {
    echo "${OUTPUT}" >&2; return 1
  }

  [[ "${HASDATA}" = 'true' ]] &&
    jq . <<<"${OUTPUT}" || { jq . <<<"${OUTPUT}" >&2; return 1; }
}

libocjson.json5tojson() {
  # Convert lazy JSON5 style ',' to strict JSON.
  perl -0777 -pe 's/,\s*([}\]])/$1/g' |jq .
}

libocjson.catjson() {
  # $*: (JSON) files.  Read JSON from stdin and/or files $*, print the
  # concatenation to stdout.  JSON5 style lazy ','-s in the input will
  # be converted to stict JSON.  Note that the output of concatenated
  # JSON is not JSON; use just a single JSON input to get JSON output.

  declare -a JSONMAP
  [[ ! -t '0' ]] && mapfile -t JSONMAP < <( json5tojson )

  local ARGV; for ARGV in "${@}"; do
    [[ -f "${ARGV}" ]] &&
      mapfile -t -O "${#JSONMAP[@]}" JSONMAP < <( json5tojson <"${ARGV}" )
  done

  [[ -n "${JSONMAP}" ]] && libocjson.serialize JSONMAP || echo '{}'
}

libocjson.update_opencodejson() {
  # Modify or construct a basic, somewhat opinionated, OpenCode
  # opencode.json configuration file.  If $PROVIDER and optionally
  # $PROVIDERNAME, $BASEURL is set, setup this provider (without
  # models, see 'libocjson.update_opencodejson_models()').
 
  eval "$(libocjson.getopt "${@}")"

  declare -a JQARGV
  [[ -t '0' ]] && JQARGV+=( '-n' )

  declare -a JQPROG=(
    # basic OpenCode opencode.json configuration
    '."$schema" |= ( . // "https://opencode.ai/config.json" )'
    '| .share |= ( . // "disabled" )'
    '| .theme |= ( . // "system" )'
    #'| .model |= ( . // $provider + "/some_default_model" )'
    #'| .small_model |= ( . // "$provider + "/some_default_small_model" )'
    #'| .disabled_providers |= ( . // [] )'
    '| .disabled_providers |= ( . + ["opencode"] | unique )'
  )

  # $PROVIDER is optional
  [[ -v PROVIDER ]] && {
    JQARGV+=( '--arg' 'provider' "${PROVIDER}" )
    JQPROG+=(
      # build 'provider[$provider] {}', keep existing object
      '| .provider |= ( . // {} )'
      '| .provider[$provider] |= ( . // {} )'
      '| .provider[$provider] += { npm: "@ai-sdk/openai-compatible" }'
    )
  }

  # $PROVIDERNAME is optional
  [[ -v PROVIDER && -v PROVIDERNAME ]] && {
    JQARGV+=( '--arg' 'providername' "${PROVIDERNAME}" )
    JQPROG+=( '| .provider[$provider] += { name: $providername }' )
  }

  # $BASEURL is optional
  [[ -v PROVIDER && -v BASEURL ]] && {
    JQARGV+=( '--arg' 'baseurl' "${BASEURL}" )
    JQPROG+=( '| .provider[$provider].options |= ( . + { baseURL: $baseurl } )' )
  }

  jq "${JQARGV[@]}" "${JQPROG[*]}"
}

libocjson.update_opencodejson_models() {
  # Modify (or construct) an OpenCode opencode.json configuration file,
  # query the OpenAI compatible API endpoint $BASEURL/models for models
  # using the API key $APIKEY and add the models found to the provider
  # $PROVIDER.

  eval "$(libocjson.getopt "${@}")"

  # $APIKEY and $BASEURL are used by libocjson.get_models()
  local APIKEY="${APIKEY:?${FUNCNAME}() need '-k' APIKEY}"
  local BASEURL="${BASEURL:?${FUNCNAME}() need '-b' BASEURL}"

  # $PROVIDER is the provider to modify (or create)
  local PROVIDER="${PROVIDER:?${FUNCNAME}() need '-p' PROVIDER}"

  declare -a JQARGV
  [[ -t '0' ]] && JQARGV+=( '-n' )

  JQARGV+=( '--arg' 'provider' "${PROVIDER}" )

  declare -a JQPROG=(
    '.provider |= ( . // {} )'
    '| .provider[$provider] |= ( . // {} )'
    '| ( .provider[$provider].models // {} ) as $existing'
    '| ( $models[0].data'
      '| map(.id)'
      '| sort'
      '| unique'
      '| map( { key: ., value: { name: . } } )'
      '| from_entries ) as $new'
    '| .provider[$provider].models = ( $existing + $new )'
  )

  # Process substitution is performed simultaneously with variable
  # expansion; hence the <(...) can't be stuffed in an $JQARGV array
  # since the process substitution would take place at assignment time.
  # There seems to be no cleaner way...?

  jq "${JQARGV[@]}" \
    --slurpfile models <(libocjson.get_models) "${JQPROG[*]}"
}

libocjson.update_opencodejson_apikey() {
  # Modify or construct an OpenCode opencode.json configuration file,
  # add the provider $PROVIDER with the API key $APIKEY.

  eval "$(libocjson.getopt "${@}")"
  local APIKEY="${APIKEY:?${FUNCNAME}() need '-k' APIKEY}"
  local PROVIDER="${PROVIDER:?${FUNCNAME}() need '-p' PROVIDER}"

  declare -a JQARGV
  [[ -t '0' ]] && JQARGV+=( '-n' )

  JQARGV+=(
    '--arg' 'provider' "${PROVIDER}"
    '--arg' 'apikey' "${APIKEY}"
  )

  declare -a JQPROG=(
    '.provider |= ( . // {} )'
    '| .provider[$provider] |= ( . // {} )'
    '| .provider[$provider].options |= ( . // {} )'
    '| .provider[$provider].options |= ( . + { apiKey: $apikey } )'
  )

  jq "${JQARGV[@]}" "${JQPROG[*]}"
}

libocjson.update_authjson() {
  # Modify or construct an OpenCode auth.json authorization config file,
  # add the provider $PROVIDER with the API key $APIKEY.

  eval "$(libocjson.getopt "${@}")"
  local APIKEY="${APIKEY:?${FUNCNAME}() need '-k' APIKEY}"
  local PROVIDER="${PROVIDER:?${FUNCNAME}() need '-p' PROVIDER}"

  declare -a JQARGV
  [[ -t '0' ]] && JQARGV+=( '-n' )

  JQARGV+=(
    '--arg' 'provider' "${PROVIDER}"
    '--arg' 'apikey' "${APIKEY}"
  )

  declare -a JQPROG=(
    '.[$provider] |= ( . // {} )'
    '| .[$provider] |= ( . + { type: "api", key:  $apikey } )'
  )

  jq "${JQARGV[@]}" "${JQPROG[*]}"
}

# functions declared in this library, determined by name prefix
declare -a LIBFUNCS
mapfile -t LIBFUNCS < <(compgen -A function 'libocjson.')

# use/export the library function if it's not already declared
for FUNC in "${LIBFUNCS[@]}"; do
  [[ -n "$(type -t "${FUNC#'libocjson.'}")" ]] ||
    eval "${FUNC#'libocjson.'}() { ${FUNC} \"\${@}\"; }"
done

# we may be executed instead of being sourced
case "${IAM}" in 'libocjson-'*)
  CMD="libocjson.${1#'libocjson.'}"; shift
  [ "$(type -t "${CMD}" )" = 'function' ] && "${CMD}" "${@}"
;; esac

