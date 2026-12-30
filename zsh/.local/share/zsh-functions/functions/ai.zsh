ai() {
    local cmd="pi"
    if [[ "$PWD" == */vr/* || "$PWD" == */vr ]]; then
        cmd="claude"
    elif [[ ${(L)PWD} == *personal* ]]; then
        cmd="agy"
    fi
    sops exec-env "$HOME/.secrets/secrets.enc.yaml" "$cmd${1:+ ${(q)@}}"
}
