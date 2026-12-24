function gbt --description 'Find Git tasks and switch projects'
    if test (count $argv) -eq 1
        if contains -- "$argv[1]" -h --help
            command gbt $argv
            return $status
        end
    end

    set -l repo (command gbt --print0 $argv | string split0)
    or return $status

    if test (count $repo) -eq 1
        cd -- "$repo"
    end
end
