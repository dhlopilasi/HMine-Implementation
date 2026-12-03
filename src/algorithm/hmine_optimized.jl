# Optimized HMine variant used for the required performance study.
# The mining order and output semantics are kept identical to `run_hmine`.

function build_hstruct_mem_opt(
    transactions::Vector{Vector{Int}},
    minsup::Int,
)::Tuple{HStructMem, Vector{ItemTidset}, Vector{Int}}
    tidsets = build_tidsets(transactions)
    frequent_items = filter_frequent(tidsets, minsup)

    original_items = [candidate.item for candidate in frequent_items]
    compact_item = Dict{Int, Int}(item => rank for (rank, item) in enumerate(original_items))
    database = Vector{Vector{Int}}(undef, length(transactions))
    item_links = Dict(rank => HLink[] for rank in eachindex(original_items))
    compact_frequent_items = ItemTidset[
        ItemTidset(rank, candidate.tidset, candidate.support)
        for (rank, candidate) in enumerate(frequent_items)
    ]

    for index in eachindex(transactions)
        filtered = Int[]
        sizehint!(filtered, length(transactions[index]))

        for item in transactions[index]
            compact = get(compact_item, item, 0)
            compact == 0 || push!(filtered, compact)
        end

        sort!(filtered)
        database[index] = filtered

        @inbounds for pos in eachindex(filtered)
            push!(item_links[filtered[pos]], HLink(index, pos))
        end
    end

    return HStructMem(database, item_links), compact_frequent_items, original_items
end

function collect_projected_links_bucket!(
    projected_links::Dict{Int, Vector{HLink}},
    database::Vector{Vector{Int}},
    links::Vector{HLink},
    max_item::Int,
    minsup::Int,
)::Nothing
    buckets = Vector{Vector{HLink}}(undef, max_item)
    touched = Int[]
    sizehint!(touched, min(max_item, length(links)))

    @inbounds for link in links
        transaction = database[Int(link.tid)]

        for pos in (Int(link.pos) + 1):length(transaction)
            item = transaction[pos]
            if !isassigned(buckets, item)
                buckets[item] = HLink[]
                sizehint!(buckets[item], min(length(links), 8))
                push!(touched, item)
            end
            push!(buckets[item], HLink(link.tid, pos))
        end
    end

    for item in touched
        length(buckets[item]) >= minsup && (projected_links[item] = buckets[item])
    end

    return nothing
end

function collect_projected_links_dict!(
    projected_links::Dict{Int, Vector{HLink}},
    database::Vector{Vector{Int}},
    links::Vector{HLink},
    minsup::Int,
)::Nothing
    counts = Dict{Int, Int}()
    sizehint!(counts, length(links))

    @inbounds for link in links
        transaction = database[Int(link.tid)]

        for pos in (Int(link.pos) + 1):length(transaction)
            item = transaction[pos]
            counts[item] = get(counts, item, 0) + 1
        end
    end

    for (item, count) in counts
        count >= minsup && (projected_links[item] = HLink[])
    end

    isempty(projected_links) && return nothing

    @inbounds for link in links
        transaction = database[Int(link.tid)]

        for pos in (Int(link.pos) + 1):length(transaction)
            item_links = get(projected_links, transaction[pos], nothing)
            item_links === nothing || push!(item_links, HLink(link.tid, pos))
        end
    end

    return nothing
end

function collect_projected_links_opt(
    database::Vector{Vector{Int}},
    links::Vector{HLink},
    max_item::Int,
    minsup::Int,
    use_bucket::Bool,
)::Dict{Int, Vector{HLink}}
    projected_links = Dict{Int, Vector{HLink}}()
    sizehint!(projected_links, min(max_item, length(links)))

    if use_bucket
        collect_projected_links_bucket!(projected_links, database, links, max_item, minsup)
    else
        collect_projected_links_dict!(projected_links, database, links, minsup)
    end

    return projected_links
end

function hmine_mem_opt!(
    prefix::Vector{Int},
    links::Vector{HLink},
    database::Vector{Vector{Int}},
    minsup::Int,
    results::Vector{PatternResult},
    max_item::Int,
    original_items::Vector{Int},
    use_bucket::Bool,
)::Nothing
    length(links) < minsup && return nothing

    projected_links = collect_projected_links_opt(database, links, max_item, minsup, use_bucket)
    candidates = Vector{Tuple{Int, Vector{HLink}}}()
    sizehint!(candidates, length(projected_links))

    for (item, candidate_links) in projected_links
        push!(candidates, (item, candidate_links))
    end

    sort!(candidates, by = candidate -> (length(candidate[2]), candidate[1]))

    for (item, candidate_links) in candidates
        support = length(candidate_links)
        push!(prefix, item)
        push!(results, PatternResult([original_items[compact] for compact in prefix], support))
        hmine_mem_opt!(
            prefix,
            candidate_links,
            database,
            minsup,
            results,
            max_item,
            original_items,
            use_bucket,
        )
        pop!(prefix)
    end

    return nothing
end

function run_hmine_opt(transactions::Vector{Vector{Int}}, minsup::Int)::Vector{PatternResult}
    minsup > 0 || throw(ArgumentError("minsup phai lon hon 0"))

    hstruct, frequent_items, original_items = build_hstruct_mem_opt(transactions, minsup)
    isempty(frequent_items) && return PatternResult[]

    max_item = length(frequent_items)
    use_bucket = true
    results = PatternResult[]
    sizehint!(results, length(frequent_items) * 4)

    for candidate in frequent_items
        prefix = Int[candidate.item]
        push!(results, PatternResult([original_items[candidate.item]], candidate.support))
        hmine_mem_opt!(
            prefix,
            hstruct.item_links[candidate.item],
            hstruct.database,
            minsup,
            results,
            max_item,
            original_items,
            use_bucket,
        )
    end

    return results
end
