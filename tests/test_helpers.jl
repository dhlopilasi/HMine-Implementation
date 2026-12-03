pattern_key(items::Vector{Int}) = join(sort(items), ',')

function load_spmf_reference(path::AbstractString)::Dict{String, Int}
    reference = Dict{String, Int}()

    open(path, "r") do io
        for raw_line in eachline(io)
            line = strip(raw_line)
            isempty(line) && continue

            parts = split(line, "#SUP:")
            length(parts) == 2 || error("Invalid SPMF output line: $line")

            items = isempty(strip(parts[1])) ? Int[] : parse.(Int, split(strip(parts[1])))
            reference[pattern_key(items)] = parse(Int, strip(parts[2]))
        end
    end

    return reference
end

function pattern_map(results::Vector{PatternResult})::Dict{String, Int}
    return Dict(pattern_key(result.items) => result.support for result in results)
end
