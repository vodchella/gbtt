function gp --description 'Find and switch projects'
    if test (count $argv) -eq 1
        if contains -- "$argv[1]" -h --help
            command gp $argv
            return $status
        end
    end

    set -l project (command gp --print0 $argv | string split0)
    or return $status

    if test (count $project) -eq 1
        cd -- "$project"
    end
end
