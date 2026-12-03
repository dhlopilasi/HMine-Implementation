function build_tidsets(transactions::Vector{Vector{Int}})::Dict{Int, Vector{Int}}
    tidsets = Dict{Int, Vector{Int}}()

    for (tid, transaction) in enumerate(transactions)
        @inbounds for item in transaction
            tidset = get!(() -> Int[], tidsets, item)
            push!(tidset, tid)
        end
    end

    return tidsets
end

function filter_frequent(tidsets::Dict{Int, Vector{Int}}, minsup::Int)::Vector{ItemTidset}
    frequent_items = ItemTidset[]

    for (item, tidset) in tidsets
        support = length(tidset)
        if support >= minsup
            push!(frequent_items, ItemTidset(item, tidset, support))
        end
    end

    sort!(frequent_items, by = candidate -> (candidate.support, candidate.item))
    return frequent_items
end

function build_hstruct_mem(
    transactions::Vector{Vector{Int}},
    minsup::Int,
)::Tuple{HStructMem, Vector{ItemTidset}}
    tidsets = build_tidsets(transactions)
    frequent_items = filter_frequent(tidsets, minsup)
    frequent_lookup = Set(candidate.item for candidate in frequent_items)

    item_order = Dict{Int,Int}(c.item => rank for (rank, c) in enumerate(frequent_items))
    item_links = Dict(candidate.item => HLink[] for candidate in frequent_items)

    database = Vector{Vector{Int}}(undef, length(transactions))
    for i in eachindex(transactions)
        filtered = [item for item in transactions[i] if item in frequent_lookup]
        sort!(filtered, by = x -> item_order[x])
        database[i] = filtered

        @inbounds for pos in eachindex(filtered)
            push!(item_links[filtered[pos]], HLink(i, pos))
        end
    end

    return HStructMem(database, item_links), frequent_items
end

function collect_projected_links(
    database::Vector{Vector{Int}},
    links::Vector{HLink},
)::Dict{Int, Vector{HLink}}
    projected_links = Dict{Int, Vector{HLink}}()

    @inbounds for link in links
        transaction = database[Int(link.tid)]

        for pos in (Int(link.pos) + 1):length(transaction)
            item_links = get!(() -> HLink[], projected_links, transaction[pos])
            push!(item_links, HLink(link.tid, pos))
        end
    end

    return projected_links
end

function hmine_mem!(
    prefix::Vector{Int},
    links::Vector{HLink},
    database::Vector{Vector{Int}},
    minsup::Int,
    results::Vector{PatternResult},
)::Nothing
    projected_links = collect_projected_links(database, links)

    candidates = sort!(
        [(item, tids) for (item, tids) in projected_links if length(tids) >= minsup],
        by = x -> (length(x[2]), x[1]),
    )
    for (item, candidate_links) in candidates
        support = length(candidate_links)
        push!(prefix, item)
        push!(results, PatternResult(copy(prefix), support))
        hmine_mem!(prefix, candidate_links, database, minsup, results)
        pop!(prefix)
    end

    return nothing
end

function run_hmine(transactions::Vector{Vector{Int}}, minsup::Int)::Vector{PatternResult}
    minsup > 0 || throw(ArgumentError("minsup phai lon hon 0"))

    hstruct, frequent_items = build_hstruct_mem(transactions, minsup)
    results = PatternResult[]

    for candidate in frequent_items
        prefix = Int[candidate.item]
        push!(results, PatternResult(copy(prefix), candidate.support))
        hmine_mem!(prefix, hstruct.item_links[candidate.item], hstruct.database, minsup, results)
    end

    return results
end
