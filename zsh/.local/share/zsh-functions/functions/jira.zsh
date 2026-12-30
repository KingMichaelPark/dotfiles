ji() {
    sops exec-env "$HOME/.secrets/secrets.enc.yaml" "jira${1:+ ${(q)@}}"
}
