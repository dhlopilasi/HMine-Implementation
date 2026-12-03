using Group_2

function print_usage()::Nothing
    println("Usage: julia --project=. main.jl input.txt output.txt minsup")
    return nothing
end

function main(args::Vector{String})::Int
    if length(args) != 3
        print_usage()
        return 1
    end

    input_path, output_path, minsup_text = args
    if !isfile(input_path)
        println("Khong tim thay file input: $input_path")
        return 1
    end

    minsup = try
        parse(Int, minsup_text)
    catch
        println("Khong the parse minsup: $minsup_text")
        return 1
    end
    minsup > 0 || begin
        println("minsup phai lon hon 0")
        return 1
    end

    transactions = load_transactions(input_path)
    results = run_hmine(transactions, minsup)
    save_frequent_itemsets(results, output_path)

    println("Da tim thay $(length(results)) tap pho bien")
    return 0
end

exit(main(ARGS))
