# Shared by the other scripts; source it, do not run it.

# Active Minikube profile. Change it with `minikube profile <name>` or
# the MINIKUBE_PROFILE variable.
PROFILE="$(minikube profile | tr -d '* ')"

require_context() {
    local context
    context="$(kubectl config current-context)"
    if [[ "$context" != "$PROFILE" ]]; then
        echo "ERROR: kubectl context is '$context' but the Minikube profile is '$PROFILE'."
        echo "Run: kubectl config use-context $PROFILE"
        exit 1
    fi
}
