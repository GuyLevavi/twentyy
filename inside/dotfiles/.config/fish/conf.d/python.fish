# Before each prompt and command: a venv whose bin/ fell off PATH goes back on
# (a login shell's /etc/profile drops it), a venv made elsewhere is named, and a
# CA path that does not exist here (twentyx's /var/lib/airgap-env) becomes ours.
# preexec too, so a value direnv just exported on cd is caught.
status is-interactive; or exit
function __twentyy_python --on-event fish_prompt --on-event fish_preexec
    if set -q TWENTYY_CA; and test -r $TWENTYY_CA
        for v in SSL_CERT_FILE REQUESTS_CA_BUNDLE CURL_CA_BUNDLE PIP_CERT GIT_SSL_CAINFO NODE_EXTRA_CA_CERTS
            set -q $v; and not test -r "$$v"; or continue
            echo "twentyy: $v=$$v does not exist here; using $TWENTYY_CA (drop it from .envrc/.env)" >&2
            set -gx $v $TWENTYY_CA
        end
    end
    set -q VIRTUAL_ENV; or return
    if not test -x $VIRTUAL_ENV/bin/python
        if test "$__twentyy_venv_said" != $VIRTUAL_ENV
            set -g __twentyy_venv_said $VIRTUAL_ENV
            echo "twentyy: $VIRTUAL_ENV has no working python (made elsewhere?): deactivate; rm -rf $VIRTUAL_ENV; uv sync" >&2
        end
    else if not contains -- $VIRTUAL_ENV/bin $PATH
        set -gx PATH $VIRTUAL_ENV/bin $PATH
    end
end
