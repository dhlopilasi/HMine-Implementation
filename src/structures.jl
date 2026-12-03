struct ItemTidset
    item::Int
    tidset::Vector{Int}
    support::Int
end

struct PatternResult
    items::Vector{Int}
    support::Int
end

struct AssociationRule
    antecedent::Vector{Int}
    consequent::Vector{Int}
    support_count::Int
    support::Float64
    confidence::Float64
    lift::Float64
end

struct HLink
    tid::Int32
    pos::Int32
end

HLink(tid::Integer, pos::Integer) = HLink(Int32(tid), Int32(pos))

struct HStructMem
    database::Vector{Vector{Int}}
    item_links::Dict{Int, Vector{HLink}}
end
