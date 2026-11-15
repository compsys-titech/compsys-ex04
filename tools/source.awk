# scope: compare all protected lines, including the two unique markers.
# input: rewrite only the dedicated .word definitions in a temporary copy.
{
    line = $0
    sub(/\r$/, "", line)
    if (mode == "input") {
        label = $1
        if (line ~ /^(r_inst|i_inst|inst_word): \.word 0x[0-9a-fA-F]+$/) {
            if (kind == "pair" && (label == "r_inst:" || label == "i_inst:")) {
                line = label " .word " (label == "r_inst:" ? first : second)
                changed[label]++
            } else if (kind == "word" && label == "inst_word:") {
                line = label " .word " first
                changed[label]++
            }
        }
        print line
        next
    }
    if (FNR == 1) { file++; stage = 0 }
    if (line == "# BEGIN TODO") {
        if (stage != 0) bad = 1
        stage = 1
    } else if (line == "# END TODO") {
        if (stage != 1) bad = 1
        stage = 2
        closed[file]++
    } else if (stage == 1) {
        sub(/#.*/, "", line)
        if (file == 2 && line ~ /[^ \t]/) body = 1
        next
    }
    outer[file] = outer[file] line "\n"
}
END {
    if (mode == "input") {
        if (kind == "pair") exit !(changed["r_inst:"] == 1 && changed["i_inst:"] == 1)
        exit !(kind == "word" && changed["inst_word:"] == 1)
    }
    if (file != 2 || bad || closed[1] != 1 || closed[2] != 1 || outer[1] != outer[2]) exit 2
    if (!body) exit 3
}
