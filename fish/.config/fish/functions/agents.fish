# fzf picker over `claude agents` sessions.
#
#   enter   attach to a background session (interactive ones live in another terminal)
#   ctrl-o  cd into the session's directory
#   ctrl-x  remove a background session from the list, stopping it if running (`claude rm`)
#   alt-x   stop a background session but keep it in the list
#   alt-a   toggle showing stopped/completed sessions
#   ctrl-r  reload
#   ctrl-/  toggle preview
#
# fzf runs its reload/preview commands through `fish --no-config`, which sources
# this file again and calls back into the `__*` subcommands below.

function agents --description 'fzf picker for Claude Code sessions (claude agents)'
    switch "$argv[1]"
        case __list
            # --all / --active, or follow the prompt when reloading from inside fzf
            set -l mode $argv[2]
            if test -z "$mode"; and string match -q 'all*' -- "$FZF_PROMPT"
                set mode --all
            end
            set -l flags
            test "$mode" = --all; and set flags --all
            claude agents --json $flags 2>/dev/null | jq -r --arg home $HOME '
                def pad($n): tostring | if length > $n then .[0:$n-1] + "…" else . + (" " * ($n - length) // "") end;
                def ago: ((now - (. / 1000)) | floor) as $s
                    | if $s < 60 then "\($s)s" elif $s < 3600 then "\($s / 60 | floor)m"
                      elif $s < 86400 then "\($s / 3600 | floor)h" else "\($s / 86400 | floor)d" end;
                def tilde: if startswith($home) then "~" + .[($home | length):] else . end;
                def esc($c): "\u001b[\($c)m";
                def title: if (.name // "") == "" then .sessionId[0:8] else .name end;
                sort_by(-.startedAt)
                # Size the name column to the longest name so search sees the whole name.
                | ((map(title | length) | max) // 8 | if . > 60 then 60 else . end) as $w
                | .[]
                | (.status // "stopped") as $st
                | ({busy: "33", idle: "32", stopped: "90"}[$st] // "35") as $c
                | (if .kind == "interactive" then "interactive" else "bg·\(.state // "?")" end) as $k
                # 1-7 are data for the bindings; 8-11 are the visible columns (9 = name, searched).
                # Start time is formatted here because `date` from an epoch differs between macOS and GNU.
                | [ .id // .sessionId, .sessionId, .kind, .cwd, (.pid // ""),
                    (.startedAt / 1000 | floor | strflocaltime("%a %b %d %H:%M")), (.name // ""),
                    "\(esc($c))● \($st | pad(8))\(esc(0))",
                    (title | pad($w)),
                    "\(esc(2))\($k | pad(12)) \(.startedAt | ago | pad(4))\(esc(0))",
                    "\(esc(34))\(.cwd | tilde)\(esc(0))"
                  ] | map(tostring | gsub("\t"; " ")) | join("\t")'

        case __toggle
            if string match -q 'all*' -- "$FZF_PROMPT"
                echo 'change-prompt(agents❯ )+reload(source $__agents_fn; agents __list --active)'
            else
                echo 'change-prompt(all agents❯ )+reload(source $__agents_fn; agents __list --all)'
            end

        case __preview
            # id sessionId kind cwd pid started name
            set -l sid $argv[3]
            set -l kind $argv[4]
            set -l meta "$kind · started $argv[7]"
            test -n "$argv[6]"; and set meta "$meta · pid $argv[6]"
            set_color --bold
            echo $argv[8]
            set_color normal
            set_color brblack
            echo $meta
            echo $argv[5]
            echo "session $sid"
            set_color normal
            echo

            # Tail of the conversation transcript. (`claude logs` is a raw terminal
            # redraw stream full of cursor movement, which fzf can't render.)
            set -l transcript ~/.claude/projects/*/$sid.jsonl
            if test -z "$transcript[1]"
                echo "(no transcript found)"
                return
            end
            tail -n 3000 $transcript[1] | jq -r '
                select((.type == "user" or .type == "assistant") and (.isMeta | not) and (.isCompactSummary | not))
                | .type as $t
                | (.message.content | if type == "string" then . else map(select(.type == "text") | .text) | join("\n") end) as $txt
                | select($txt != "" and ($txt | startswith("<") or startswith("[Request interrupted") | not))
                | (if $t == "user" then "\u001b[1;36m❯ you\u001b[0m" else "\u001b[1;35m● claude\u001b[0m" end) + "\n" + $txt + "\n"' 2>/dev/null

        case __enter
            # kind pid
            if test "$argv[2]" = interactive
                echo "change-footer:Interactive session, running in another terminal as pid $argv[3]. ctrl-o to cd there."
            else
                echo accept
            end

        case __stop __rm
            # id kind
            if test "$argv[3]" = interactive
                echo "Interactive sessions can't be stopped or removed from here"
                return
            end
            set -l cmd (string replace __ '' -- $argv[1])
            claude $cmd $argv[2] 2>&1

        case '*'
            if not command -q fzf; or not command -q jq
                echo "agents: needs fzf and jq" >&2
                return 1
            end

            # Exported so fzf's child fish processes can load this function.
            set -lx __agents_fn (functions --details agents)
            set -l self 'source $__agents_fn; agents'

            set -l out (agents __list | fzf --ansi --reverse --height=80% \
                --delimiter=\t --with-nth=8.. --nth=2 --tabstop=1 \
                --with-shell='fish --no-config -c' \
                --prompt='agents❯ ' \
                --header='enter attach · ctrl-o cd · ctrl-x rm · alt-x stop · alt-a all · ctrl-r reload' \
                --preview="$self __preview {1} {2} {3} {4} {5} {6} {7}" \
                --preview-window='right,55%,wrap,follow' \
                --expect=ctrl-o \
                --bind="enter:transform:$self __enter {3} {5}" \
                --bind="ctrl-x:transform-footer($self __rm {1} {3})+reload($self __list)" \
                --bind="alt-x:transform-footer($self __stop {1} {3})+reload($self __list)" \
                --bind="ctrl-r:change-footer()+reload($self __list)" \
                --bind="alt-a:transform:$self __toggle" \
                --bind='ctrl-/:toggle-preview')
            or return

            set -l key $out[1]
            set -l fields (string split \t -- $out[2])
            set -l id $fields[1]
            set -l kind $fields[3]
            set -l cwd $fields[4]

            if test "$key" = ctrl-o
                cd $cwd
            else if test "$kind" != interactive
                claude attach $id
            end
    end
end
