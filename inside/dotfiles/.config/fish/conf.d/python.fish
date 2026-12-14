# Each prompt: a venv whose bin/ fell off PATH goes back on, a venv made on
# another machine (twentyx's /nix/store Python) is named, and a CA bundle path
# that does not exist here (twentyx's /var/lib/airgap-env) becomes ours.
status is-interactive; or exit
function __twentyy_python --on-event fish_prompt
    if set -q TWENTYY_CA; and test -r $TWENTYY_CA
        for v in SSL_CERT_FILE REQUESTS_CA_BUNDLE CURL_CA_BUNDLE PIP_CERT GIT_SSL_CAINFO NODE_EXTRA_CA_CERTS
            set -q $v; and not test -r $$v; and set -gx $v $TWENTYY_CA
        end
    end
    set -q VIRTUAL_ENV; or return
    if not test -x $VIRTUAL_ENV/bin/python
        if test "$__twentyy_venv_said" != $VIRTUAL_ENV
            set -g __twentyy_venv_said $VIRTUAL_ENV
            echo "$VIRTUAL_ENV has no working python (made on another machine?): deactivate; rm -rf $VIRTUAL_ENV; uv sync" >&2
        end
    else if not contains -- $VIRTUAL_ENV/bin $PATH
        set -gx PATH $VIRTUAL_ENV/bin $PATH
    end
end
