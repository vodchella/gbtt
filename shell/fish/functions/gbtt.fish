function gbtt --description 'Git Branch Task Tracker'
    if test (count $argv) -gt 0
        command gbtt $argv
        return $status
    end

    set -l result (command gbtt --dispatch | string split0)
    or return $status

    if test (count $result) -lt 2
        return 1
    end

    set -l action $result[1]
    set -l selected $result[2]
    set -e result[1..2]

    switch "$action"
        case help
            command gbtt --help "$selected"
        case run
            switch "$selected"
                case gp
                    gp $result
                case gbt
                    gbt $result
                case '*'
                    command $selected $result
            end
        case '*'
            return 1
    end
end
