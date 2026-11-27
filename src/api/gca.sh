#!/bin/bash
# src/api/gca.sh

if ! type to_upper >/dev/null 2>&1; then
    SCRIPT_DIR="$(cd -- "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd -P)"
    source "${SCRIPT_DIR}/../lib/shell_compat.sh"
fi

_gca_start_date=${TODAY////-}
_gca_end_date="${next_year}-12-31"
today=${_gca_start_date}


delete_gca_lines() {
    local tempfile
    tempfile=$(mktemp) || return 1
    awk -v start_date="$1" -v end_date="$2" -v code="$3" '
        BEGIN { FS = OFS = " " }
        $1 ~ /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/ && $1 >= start_date && $1 <= end_date {
            if (code != "") {
                if ($2 == code && $0 ~ / #gc$/) {
                    next;
                }
            }
        }
        { print }
    ' "${INPUT_FILE}" >| "$tempfile"
    if [[ -s "$tempfile" ]]; then
        mv "$tempfile" "${INPUT_FILE}"
    else
        rm -f "$tempfile"
    fi
}


delete_gca_json() {
    echo "Please select an imported Google Calendar to delete:"
    for ((i=0; i<${num_gca}; i++)); do
        j=$((i+1))
        if [[ -n ${defaults["gca[$i][name]"]} ]]; then
            echo -e " [${yellow}${j}${reset}] ${defaults["gca[$i][name]"]}"
        else
            echo -e " [${yellow}${j}${reset}] Multiple calendars"
        fi
    done
    [[ $j -ne 1 ]] && echo -e " [${yellow}A${reset}] All calendars from above"
    echo -e " [${yellow}X${reset}] Cancel"
    echo

    while true; do
        read -r -p "Enter a calendar code: " choice

        choice_upper=$(to_upper "$choice")
        if [[ ( "${choice}" =~ ^[1-9][0-9]*$ && ${choice} -le ${j} && ${choice} -gt 0 ) || $choice_upper == "A" || $choice_upper == "X" ]]; then
            if [[ $choice_upper == "A" ]]; then
                selected_cal="All calendars"
            elif [[ $choice_upper == "X" ]]; then
                echo "Operation cancelled"
                echo
                return
            elif [[ -n ${defaults["gca[$((choice-1))][name]"]} && ${choice} -le ${j} ]]; then
                selected_cal="${defaults["gca[$((choice-1))][name]"]}"
            else
                selected_cal="Multiple calendars"
            fi
            echo "▸▸▸ Selected: ${selected_cal}"
            echo
            if [[ $choice_upper == "A" ]]; then
                if delete_line " #gc$"; then
                    jq 'del(.gca[] | select(.name != ""))' ${SETTINGS} > temp.json && mv temp.json ${SETTINGS}
                fi
                break
            elif [[ ${selected_cal} == "Multiple calendars" ]]; then
                delete_gca_lines ${defaults["gca[$((choice-1))][imported_date]"]} ${defaults["gca[$((choice-1))][end_date]"]} ${defaults["gca[$((choice-1))][category]"]}
                jq --arg name "${defaults["gca[$((choice-1))][name]"]}" 'del(.gca[] | select(.name == $name))' ${SETTINGS} > temp.json && mv temp.json ${SETTINGS}
            else
                delete_gca_lines ${defaults["gca[$((choice-1))][imported_date]"]} ${defaults["gca[$((choice-1))][end_date]"]}
                jq 'del(.gca[] | select(.name != ""))' ${SETTINGS} > temp.json && mv temp.json ${SETTINGS}
            fi
            echo -e "${yellow}${selected_cal}${reset} deleted successfully."
            sort_input
            echo
            break
        else
            echo "Invalid choice. Please enter a valid option."
            echo
        fi
    done
}


update_gca_json() {
    jq --arg name "${calendar_name}" --arg imported_date "${today}" --arg end_date "${_gca_end_date}" --arg category "${selected_code}" '
        if (.gca | map(select(.name == $name)) | length > 0)
        then
            .gca |= map(if .name == $name then . + {imported_date: $imported_date, end_date: $end_date, category: $category} else . end)
        else
            .gca += [{name: $name, imported_date: $imported_date, end_date: $end_date, category: $category}]
        end
' "${SETTINGS}" > temp.json && mv temp.json "${SETTINGS}"
}


import_gca() {
    local tempfile temp_output
    tempfile=$(mktemp) || return 1
    temp_output=$(mktemp) || { rm -f "$tempfile"; return 1; }

    if [[ -n $1 && -z $2 ]]; then
        arg_choice="A"
        selected_code="${1}"
        selectAll=1
    elif [[ ${#1} -eq 1 && -n $2 ]]; then
        selected_code="${1}"
        shift
        selected_calendar="$@"
    fi

    selectAll=0
    IFS=$'\n' read -d '' -ra calendar_array <<< "$calendars"

    if [[ -z ${selected_calendar} && -z ${selected_code} ]]; then
        remaining_gca=$(( ${num_lines} - ${num_gca} ))
        [[ $remaining_gca -lt 1 ]] && remaining_gca=1
        for (( remaining=0; remaining<${remaining_gca}; remaining++ )); do
            echo "Please select a Google Calendar to import:"
            for i in "${!calendar_array[@]}"; do
                if [[ -n ${calendar_array[i]} && ! "${calendar_array[i]}" =~ ^[[:space:]]*$ ]]; then
                    echo -e " [${yellow}$((i+1))${reset}] ${calendar_array[i]}"
                fi
            done
            [[ $i -ne 0 ]] && echo -e " [${yellow}A${reset}] All calendars above"
            echo -e " [${yellow}X${reset}] Don't ask me again"
            echo

            while true; do
                read -r -p "Select an option: " choice

                choice_upper=$(to_upper "$choice")
                if [[ "$choice" =~ ^[1-9][0-9]*$ && "$choice" -le "${#calendar_array[@]}" || "$choice_upper" == "A" || "$choice_upper" == "X" ]]; then
                    if [ "$choice_upper" == "X" ]; then
                        jq --argjson gca_skip 1 '.gca_skip = $gca_skip' $SETTINGS > tmp.$$.json && mv tmp.$$.json $SETTINGS && echo "▸▸▸ Selected: Don't ask me again"
                        echo
                        rm -f "$tempfile" "$temp_output"
                        return
                    elif [ "$choice_upper" == "A" ]; then
                        selectAll=1
                        remaining=${remaining_gca}
                        echo "▸▸▸ Selected: All calendars"
                        echo
                        break
                    else
                        selected_calendar="${calendar_array[choice-1]}"
                        echo "▸▸▸ Selected: ${selected_calendar}"
                        echo
                        break
                    fi
                else
                    echo "Invalid choice. Please enter a valid option."
                    echo
                fi
            done

            echo "Select a corresponding category:"
            jq -r '.categories | to_entries[] | select(.key != "0") | "\(.key)\t\(.value.name)"' ${SETTINGS} | awk -v yellow="${yellow}" -v reset="${reset}" 'BEGIN{FS="\t"}{printf " [%s%s%s] %s\n", yellow, $1, reset, $2}'
            echo

            while true; do
                read -r -p "Enter a category code: " choice

                if [[ -z ${defaults["categories[${choice}][name]"]} ]]; then
                    echo "Invalid choice. Please enter a valid option."
                    echo
                else
                    selected_code="${choice}"
                    echo "▸▸▸ Selected: ${defaults["categories[${choice}][name]"]}"
                    echo
                    break
                fi
            done

            yes_no "Import another Google Calendar?"
            if [[ $user_input == "yes" ]] ; then
                echo
            else
                break
            fi
        done
    fi

    if [[ ${selectAll} -ne 1 ]]; then
        events=$(gcalcli --calendar "${selected_calendar}" agenda --tsv "${_gca_start_date}" "${_gca_end_date}" | awk '{print $1, $2, substr($0, index($0, $5))}')
    else
        events=$(gcalcli agenda --tsv "${_gca_start_date}" "${_gca_end_date}" | awk '{print $1, $2, substr($0, index($0, $5))}')
    fi

    echo "$events" | while read -r line; do
        date=$(echo $line | awk '{print $1}')
        time=$(echo $line | awk '{print $2}')
        summary=$(echo $line | cut -d' ' -f3-)

        # gcalcli already emits ISO 8601 (YYYY-MM-DD); keep as-is
        if [[ ! $date =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ || $date < $today ]]; then
            continue
        fi

        shopt -s nocasematch
        if [[ $summary =~ (birthday|name day|anniversary)$ ]]; then
            code=4
        else
            code=$selected_code
        fi
        shopt -u nocasematch

        if [[ $time == "00:00" ]]; then
            echo "$date $code $summary #gc"
        else
            echo "$date $code $time $summary #gc"
        fi
    done >| "$tempfile"

    while IFS= read -r line; do
        leading=$(echo "$line" | awk '{print substr($0, 1, 11)}')
        trailing=$(echo "$line" | awk '{print substr($0, 13)}')

        escaped_trailing=$(escape_regex "$trailing")
        if ! grep "^${leading}[[:alnum:]]${escaped_trailing}$" "$INPUT_FILE" >/dev/null; then
            echo "$line" >> "$temp_output"
        fi
    done < "$tempfile"

    if [ $(grep -c . "$temp_output") -gt 0 ]; then
        grep . "$temp_output" >> "$INPUT_FILE"
        if [[ ${selectAll} -ne 1 ]]; then
            calendar_name="${selected_calendar}"
            update_gca_json
        else
            for i in "${!calendar_array[@]}"; do
                if [[ -n ${calendar_array[$i]} && ! "${calendar_array[$i]}" =~ ^[[:space:]]*$ ]]; then
                    calendar_name="${calendar_array[$i]}"
                    update_gca_json
                fi
            done
        fi
    fi

    rm -f "$tempfile" "$temp_output"
}

gca() {
    calendars=$(gcalcli list 2>/dev/null | awk 'NR>2 && NF {print substr($0, index($0, $3))}' | sed -E 's/\x1B\[[0-9;]*[a-zA-Z]//g')
    num_lines=$(echo "$calendars" | wc -l)

    if [[ -n "$calendars" ]]; then
        if [[ -z "$@" ]]; then
            import_gca
        else
            import_gca "$@"
        fi
    fi
}


gca_auto_update() {
    for (( i=0; i<${#outdated_names[@]}; i++ )); do
        j=${outdated_index[$i]}
        gca "${defaults["gca[$j][category]"]}" "${defaults["gca[$j][name]"]}"
    done
}
