if command -v claude.exe >/dev/null 2>&1 && ! command -v claude >/dev/null 2>&1; then
    alias claude='claude.exe'
fi

if command -v dotnet.exe >/dev/null 2>&1 && ! command -v dotnet >/dev/null 2>&1; then
    alias dotnet='dotnet.exe'
fi

# Linux Go has to be on PATH before the go.exe fallback is decided, or the
# fallback always wins and go install builds Windows binaries from WSL
for _d in /usr/local/go/bin "$HOME/go/bin"; do
    case ":$PATH:" in
        *":$_d:"*) ;;
        *) [ -d "$_d" ] && PATH="$PATH:$_d" ;;
    esac
done
unset _d

if command -v go.exe >/dev/null 2>&1 && ! command -v go >/dev/null 2>&1; then
    alias go='go.exe'
fi

if command -v kubectl.exe >/dev/null 2>&1 && ! command -v kubectl >/dev/null 2>&1; then
    alias kubectl='kubectl.exe'
fi

# repos under /mnt are Windows-owned: their worktree pointers, line endings and
# index state belong to Windows git, so dispatch on where the repo lives
if command -v git.exe >/dev/null 2>&1; then
    git() {
        if [[ "$PWD" == /mnt/* ]]; then
            git.exe "$@"
        else
            command git "$@"
        fi
    }
fi


# nvim config lives in %LOCALAPPDATA%\nvim on the Windows side
if command -v nvim.exe >/dev/null 2>&1 && ! command -v nvim >/dev/null 2>&1; then
    alias nvim='nvim.exe'
fi

_dotfiles="${DOTFILES:-$(dirname "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")")}"
if [ -d "$_dotfiles/commands" ]; then
    for _f in "$_dotfiles"/commands/*.ts "$_dotfiles"/commands/*.sh; do
        [ -e "$_f" ] || continue
        case "$_f" in *.test.*) continue ;; esac
        _n="$(basename "$_f")"
        _n="${_n%.*}"
        case "$_f" in
            *.ts)
                _p="$_f"
                command -v wslpath >/dev/null 2>&1 && _p="$(wslpath -w "$_f")"
                eval "${_n}() { node.exe \"$_p\" \"\$@\"; }"
                ;;
            *.sh)
                eval "${_n}() { bash \"$_f\" \"\$@\"; }"
                ;;
        esac
    done

    if [ -f "$_dotfiles/commands/aliases.conf" ]; then
        while IFS='=' read -r _n _c; do
            case "$_n" in ''|\#*) continue ;; esac
            eval "${_n}() { $_c \"\$@\"; }"
        done < "$_dotfiles/commands/aliases.conf"
    fi
fi

if [ -x "$_dotfiles/tmux/fix-winsize" ]; then
    eval "tmux() {
        if [ -z \"\$TMUX\" ] && [ -t 0 ] && [ -t 1 ]; then
            \"$_dotfiles/tmux/fix-winsize\" tmux \"\$@\"
        else
            command tmux \"\$@\"
        fi
    }"
fi
unset _dotfiles _f _n _p _c

case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) [ -d "$HOME/.local/bin" ] && PATH="$HOME/.local/bin:$PATH" ;;
esac

if command -v starship >/dev/null 2>&1; then
    eval "$(starship init bash)"
fi
