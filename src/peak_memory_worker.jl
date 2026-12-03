using Group_2

function main(args::Vector{String})::Int
    length(args) == 4 || return 1

    algorithm, dataset_path, minsup_text, status_path = args
    minsup = parse(Int, minsup_text)
    try
        transactions = load_transactions(dataset_path)

        if algorithm == "baseline"
            run_hmine(transactions, minsup)
        elseif algorithm == "optimized"
            run_hmine_opt(transactions, minsup)
        else
            error("Unknown algorithm: $algorithm")
        end

        write(status_path, "OK\n")
        return 0
    catch err
        write(status_path, "ERROR: " * sprint(showerror, err) * "\n")
        return 1
    end
end

exit(main(ARGS))
