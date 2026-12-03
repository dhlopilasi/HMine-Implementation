function set_fixed_seed!(seed::Int = 42)::Int
    Random.seed!(seed)
    return seed
end

function load_transactions(file_path::AbstractString)::Vector{Vector{Int}}
    transactions = Vector{Vector{Int}}()

    open(file_path, "r") do io
        for raw_line in eachline(io)
            line = strip(raw_line)
            isempty(line) && continue
            startswith(line, '#') && continue
            startswith(line, '%') && continue
            startswith(line, '@') && continue
            items = parse.(Int, split(line))
            push!(transactions, sort!(unique(items)))
        end
    end

    return transactions
end

function save_frequent_itemsets(results::Vector{PatternResult}, path::AbstractString)::Nothing
    open(path, "w") do io
        for result in results
            line = string(join(sort(result.items), ' '), " #SUP: ", result.support)
            write(io, line, '\n')
        end
    end

    return nothing
end

function load_excluded_items(path::AbstractString)::Set{String}
    excluded = Set{String}()

    open(path, "r") do io
        for raw_line in eachline(io)
            line = strip(raw_line)
            isempty(line) && continue
            startswith(line, '#') && continue
            push!(excluded, lowercase(line))
        end
    end

    return excluded
end

function load_groceries(
    path::AbstractString;
    excluded_items::Set{String} = Set{String}(),
)::Vector{Vector{String}}
    transactions = Vector{Vector{String}}()

    open(path, "r") do io
        for raw_line in eachline(io)
            line = strip(raw_line)
            isempty(line) && continue

            items = String[]
            seen = Set{String}()

            for raw_item in split(line, ',')
                item = strip(raw_item)
                isempty(item) && continue
                lowercase(item) in excluded_items && continue

                if !(item in seen)
                    push!(seen, item)
                    push!(items, item)
                end
            end

            isempty(items) || push!(transactions, items)
        end
    end

    return transactions
end

function build_item_mapping(transactions::Vector{Vector{String}})::Dict{String, Int}
    unique_items = Set{String}()

    for transaction in transactions
        union!(unique_items, transaction)
    end

    sorted_items = sort!(collect(unique_items))
    return Dict(item => index for (index, item) in enumerate(sorted_items))
end

function save_transactions(transactions::Vector{Vector{Int}}, output_path::AbstractString)::Nothing
    open(output_path, "w") do io
        for transaction in transactions
            write(io, join(transaction, ' '), '\n')
        end
    end

    return nothing
end

function save_mapping(item_to_id::Dict{String, Int}, output_path::AbstractString)::Nothing
    ordered = sort!(collect(item_to_id), by = entry -> entry[2])

    open(output_path, "w") do io
        write(io, "item_id\titem_name\n")
        for (item_name, item_id) in ordered
            write(io, string(item_id, '\t', item_name, '\n'))
        end
    end

    return nothing
end

function load_item_mapping(path::AbstractString)::Dict{Int, String}
    mapping = Dict{Int, String}()

    open(path, "r") do io
        first_line = true
        for raw_line in eachline(io)
            if first_line
                first_line = false
                continue
            end

            line = strip(raw_line)
            isempty(line) && continue

            item_id_text, item_name = split(line, '\t'; limit = 2)
            mapping[parse(Int, item_id_text)] = item_name
        end
    end

    return mapping
end

function prepare_groceries_dataset(
    raw_path::AbstractString;
    excluded_path::Union{Nothing, AbstractString} = nothing,
)::Tuple{Vector{Vector{Int}}, Dict{String, Int}}
    excluded_items = isnothing(excluded_path) ? Set{String}() : load_excluded_items(excluded_path)
    raw_transactions = load_groceries(raw_path; excluded_items = excluded_items)
    item_to_id = build_item_mapping(raw_transactions)

    encoded_transactions = Vector{Vector{Int}}(undef, length(raw_transactions))
    for index in eachindex(raw_transactions)
        transaction = raw_transactions[index]
        encoded_transactions[index] = sort!([item_to_id[item] for item in transaction])
    end

    return encoded_transactions, item_to_id
end

function pretty_items(items::Vector{Int}, mapping::Dict{Int, String})::String
    return join([get(mapping, item, string(item)) for item in items], ", ")
end

function save_rules(
    rules::Vector{AssociationRule},
    output_path::AbstractString,
    mapping::Dict{Int, String},
    top_k::Int,
)::Nothing
    limited_rules = top_k > 0 ? first(rules, min(top_k, length(rules))) : rules

    open(output_path, "w") do io
        write(
            io,
            "rank\tantecedent_ids\tconsequent_ids\tsupport_count\tsupport\tconfidence\tlift\tantecedent_items\tconsequent_items\n",
        )

        for (rank, rule) in enumerate(limited_rules)
            line = string(
                rank,
                '\t',
                join(rule.antecedent, ','),
                '\t',
                join(rule.consequent, ','),
                '\t',
                rule.support_count,
                '\t',
                round(rule.support; digits = 6),
                '\t',
                round(rule.confidence; digits = 6),
                '\t',
                round(rule.lift; digits = 6),
                '\t',
                pretty_items(rule.antecedent, mapping),
                '\t',
                pretty_items(rule.consequent, mapping),
                '\n',
            )
            write(io, line)
        end
    end

    return nothing
end
