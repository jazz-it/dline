#!/usr/bin/env bash
# src/utils/_controller.sh

# Replace spaces outside ANSI codes
replace_spaces() {
    local original_string="$1"
    local injection_string="$2"
    echo "$original_string" | awk -v inject="$injection_string" 'BEGIN{RS="\\\\033\\\\\\\\[0m "; ORS="\\\\033\\\\\\\\[0m"inject}{print $0}' | head -c -${#injection_string}
}


trunc_desc() {
    if (( ${#1} > MAX_LINE_LENGTH-length )); then
        desc_truncated="${1:0:(( MAX_LINE_LENGTH - length ))}…"
    else
        desc_truncated=${description}
    fi
}


tiny_text() {
    local input="$1"
    local -A map=(
        ['a']='ᵃ' ['b']='ᵇ' ['c']='ᶜ' ['d']='ᵈ' ['e']='ᵉ'
        ['f']='ᶠ' ['g']='ᵍ' ['h']='ʰ' ['i']='ⁱ' ['j']='ʲ'
        ['k']='ᵏ' ['l']='ˡ' ['m']='ᵐ' ['n']='ⁿ' ['o']='ᵒ'
        ['p']='ᵖ' ['q']='q' ['r']='ʳ' ['s']='ˢ' ['t']='ᵗ'
        ['u']='ᵘ' ['v']='ᵛ' ['w']='ʷ' ['x']='ˣ' ['y']='ʸ'
        ['z']='ᶻ' ['A']='ᴬ' ['B']='ᴮ' ['C']='ᶜ' ['D']='ᴰ'
        ['E']='ᴱ' ['F']='ᶠ' ['G']='ᴳ' ['H']='ᴴ' ['I']='ᴵ'
        ['J']='ᴶ' ['K']='ᴷ' ['L']='ᴸ' ['M']='ᴹ' ['N']='ᴺ'
        ['O']='ᴼ' ['P']='ᴾ' ['Q']='Q' ['R']='ᴿ' ['S']='ˢ'
        ['T']='ᵀ' ['U']='ᵁ' ['V']='ⱽ' ['W']='ᵂ' ['X']='ˣ'
        ['Y']='ʸ' ['Z']='ᶻ' ['0']='⁰' ['1']='¹' ['2']='²'
        ['3']='³' ['4']='⁴' ['5']='⁵' ['6']='⁶' ['7']='⁷'
        ['8']='⁸' ['9']='⁹' ['(']='⁽' [')']='⁾' ['-']='⁻'
        ['+']='⁺'
    )
    output=""
    for (( i=0; i<${#input}; i++ )); do
        char="${input:$i:1}"
        output+="${map[$char]:-$char}"
    done
    echo "$output"
}


# Merge foreground and a background ANSI color codes for the weekends
get_bg_color() {
    local fg_color=${color_weekends:-"\033[38;5;233m"}
    local color_code=$1
    local fg_color_code=$(echo $fg_color | sed -e 's/m$//' -e 's/^\\033\[//')
    local bg_color=$(echo $color_code | grep -oP '(?<=48;5;)\d+')

    if [[ -n $bg_color ]]; then
        echo -e "\033[${fg_color_code};48;5;${bg_color}m"
    else
        bg_color=$(echo $color_code | grep -oP '(?<=4)\d')
        if [[ -n $bg_color ]]; then
            case $bg_color in
                0) bg_color=16 ;;
                1) bg_color=124 ;;
                2) bg_color=22 ;;
                3) bg_color=94 ;;
                4) bg_color=18 ;;
                5) bg_color=54 ;;
                6) bg_color=30 ;;
                7) bg_color=15 ;;
            esac
            echo "\033[${fg_color_code};48;5;${bg_color}m"
        fi
    fi
}


# Toggle the visibility of a certain category in calendar details
toggle_show() {
    if [[ -n ${1} ]]; then
        for key in "$@"; do
            if [[ -n ${defaults["categories[$key][name]"]} ]]; then
                local show="${defaults["categories[$key][show]"]}"
                local name="${defaults["categories[$key][name]"]}"
            else
                echo "Error: Category '$key' not found."
                continue
            fi

            local new_show=$((1 - $show))
            jq ".categories.\"$key\".show = $new_show" $SETTINGS > tmp.$$.json && mv tmp.$$.json $SETTINGS
            local notice=$(if [[ $new_show -eq 1 ]]; then echo "VISIBLE"; else echo "HIDDEN"; fi)
            echo "Category '$name' is now $notice in a detailed view."
        done
    fi
    echo "Current visibility of all categories:"
    jq -r '.categories | to_entries[] | "\(.key): \(.value.name)\t\(.value.show)"' $SETTINGS | sed "s/1$/ON/g" | sed 's/0$/OFF/g' | column -t -s $'\t' | sed 's/^/ /'
}


# Toggle the visibility of calendar details
toggle_school() {
    local work_day="WORK DAY"
    local holiday="HOLIDAY"
    local school_category_name=${defaults["categories[8][name]"]}
    if [[ -n $1 && $1 -eq 0 ]]; then
        local new_school=0
        local notice=${work_day}
    elif [[ $1 -eq 1 ]]; then
        local new_school=1
        local notice=${holiday}
    else
        local new_school=${defaults["school"]}
        local notice=$(if [[ $new_school -eq 1 ]]; then echo "${holiday}"; else echo "${work_day}"; fi)
    fi
    if [[ -n $1 ]]; then
        jq --argjson new_school $new_school '.school = $new_school' $SETTINGS > tmp.$$.json && mv tmp.$$.json $SETTINGS
    fi
    echo "'${school_category_name}' is currently set as a ${notice} period."
}


# Toggle the visibility of calendar details
toggle_legend() {
    if [[ -z $legend || $legend -eq 0 ]]; then
        local new_legend=1
        local notice="ON"
    else
        local new_legend=0
        local notice="OFF"
    fi
    jq --argjson new_legend $new_legend '.legend = $new_legend' $SETTINGS > tmp.$$.json && mv tmp.$$.json $SETTINGS && echo "Print legend: $notice"
}


# Toggle the visibility of calendar details
toggle_print_details() {
    if [[ -z $verbose || $verbose -eq 0 ]]; then
        local new_verbose=1
        local notice="ON"
    else
        local new_verbose=0
        local notice="OFF"
    fi
    jq --argjson new_verbose $new_verbose '.verbose = $new_verbose' $SETTINGS > tmp.$$.json && mv tmp.$$.json $SETTINGS && echo "Print details: $notice"
}


get_value() {
    local key=$1
    local attr1=$2
    local attr2=$3

    if [[ -n $attr1 ]]; then
        key="${key}[$attr1]"
    fi
    if [[ -n $attr2 ]]; then
        key="${key}[$attr2]"
    fi

    echo "${defaults[$key]}"
}


parse_json() {
    local json
    json=$(jq -r '.' "${SETTINGS}")

    i=0
    while IFS="=" read -r key value; do
        for attr in name color bullet range show; do
            defaults["categories[$key][$attr]"]=$(echo "$value" | jq -r ".$attr // \"\"")
        done
        ((i++))
    done < <(echo "$json" | jq -r '(.categories // {}) | to_entries[] | "\(.key)=\(.value)"')
    num_categories=${i}

    i=0
    while IFS="=" read -r key value; do
        for attr in pid time_created time_scheduled name; do
            defaults["reminders[$i][$attr]"]=$(echo "$value" | jq -r ".$attr // \"\"")
        done
        ((i++))
    done < <(echo "$json" | jq -r '(.reminders // []) | to_entries[] | "\(.key)=\(.value)"')
    num_reminders=${i}

    i=0
    while IFS="=" read -r key value; do
        for attr in name imported_date end_date category; do
            defaults["gca[$i][$attr]"]=$(echo "$value" | jq -r ".$attr // \"\"")
        done
        ((i++))
    done < <(echo "$json" | jq -r '(.gca // []) | to_entries[] | "\(.key)=\(.value)"')
    num_gca=${i}

    i=0
    while IFS="=" read -r key value; do
        for attr in slug name url username password category start_date end_date imported_date sync_interval_hours synced_at; do
            defaults["caldav[$i][$attr]"]=$(echo "$value" | jq -r ".$attr // \"\"")
        done
        ((i++))
    done < <(echo "$json" | jq -r '(.caldav // []) | to_entries[] | "\(.key)=\(.value)"')
    num_caldav=${i}

    for attr in verbose legend school scheduled_cleanup oha_imported oha_country_iso oha_language_iso oha_subdivision_iso gca_skip process_overdues; do
        defaults["$attr"]=$(echo "$json" | jq -r ".$attr // \"\"")
    done
}


assign_categories() {
    if [[ -z $categories ]]; then
        categories=$(jq -r '.categories' $SETTINGS)
    fi

    while IFS="=" read -r key value; do
        for attr in name color bullet range show; do
            JSON_array["k${key}_${attr}"]=$(echo $value | jq -r .${attr})
        done
    done < <(echo "$categories" | jq -r 'to_entries[] | "\(.key)=\(.value)"')
}


# Validate a date string in YYYY-MM-DD format
validate_date() {
    if [[ $1 =~ $date_regex ]]; then
        IFS="-" read -r year month day <<< "$1"
        month=$((10#$month))
        day=$((10#$day))
        if ((year >= 2020 && year <= 2499 && month >= 1 && month <= 12 && day >= 1 && day <= 31)); then
            return 0
        fi
    fi
    return 1
}


add_thousand_separators() {
    echo "$(printf "%'.f\n" "${1}")"
}


# Remove ANSI escape codes
strip_escape_codes() {
    echo -e "$1" | sed 's/\x1b\[[0-9;]*m//g'
}


# Calculate the length of the longest string in an array
max_length() {
    local array=("$@")
    local max=-1
    for item in "${array[@]}"; do
        item_length=$(strip_escape_codes "$item" | wc -m)
        if ((item_length > max)); then
            max=$item_length
        fi
    done
    echo $max
}


# Generate a string of spaces
spaces() {
    for ((i=0; i<$1; i++)); do
        echo -n " "
    done
}


count_group_events() {
    local custom_range
    if [[ -n ${1} && -n ${2} ]]; then
        if validate_date "${1}" && validate_date "${2}"; then
            start_date=${1}
            end_date_input=${2}
            year=${start_date:0:4}
            month=${start_date:5:2}
            day=${start_date:8:2}
            custom_range=1
        else
            echo "Invalid date format. Please use 'YYYY-MM-DD'."
            exit 1
        fi
    else
        echo "No input attributes provided. Please use 'YYYY-MM-DD'."
        exit 1
    fi
    local last_month
    local today_date
    local year_month_ago
    local prev_year
    local prev_month
    local prev_day

    weekdays_with_events=0
    weekends_with_events=0

    non_working_days=0
    working_days=0
    local next_year=$(( year + 1 ))

    sorted_lines=$(sort ${INPUT_FILE} | awk -v start="${start_date}" -v end="${end_date_input}" '
    BEGIN { FS = "-" }
    {
        year = sprintf("%04d", $1)
        month = sprintf("%02d", $2)
        day = sprintf("%02d", $3)
        date = year "-" month "-" day

        if (date >= start && date <= end) {
            print
        }
    }')

    if [ -n "${sorted_lines}" ]; then
        while IFS= read -r line; do
            local d_date=${line:0:10}
            status=${line:11:1}
            description=${line:13}

            local d_year=${d_date:0:4}
            local d_month=$((10#${d_date:5:2}))
            local d_day=$((10#${d_date:8:2}))

            local month_zeller=$d_month
            local year_zeller=$d_year

            if (( d_month < 3 )); then
                month_zeller=$((d_month + 12))
                year_zeller=$((d_year - 1))
            fi

            day_of_week=$(( (d_day + 2*month_zeller + 3*(month_zeller + 1)/5 + year_zeller + year_zeller/4 - year_zeller/100 + year_zeller/400) % 7 + 1 ))

            if [[ $day_of_week -lt 6 ]]; then
                if [[ "$d_date" < "$year-$month-$day" ]]; then
                    continue
                fi
                report_workday["$status"]=$(( ${report_workday[$status]:-0}+1 ))
                if [[ "${d_year}${d_month}${d_day}" > "${prev_year}${prev_month}${prev_day}" ]]; then
                    (( weekdays_with_events++ ))
                    prev_year="${d_year}"
                    prev_month="${d_month}"
                    prev_day="${d_day}"
                fi
                if [[ $status =~ [5-8] ]]; then
                    if [[ $status -eq 8 && $school -eq 0 ]]; then
                        continue
                    fi
                    if [[ ! " ${non_working_dates[@]} " =~ " ${d_date} " ]]; then
                        non_working_dates+=("$d_date")
                        (( non_working_days++ ))
                    fi
                fi
            else
                if [[ "$d_date" < "$year-$month-$day" ]]; then
                    continue
                fi
                (( report_weekend["$status"]++ ))
                if [[ "${d_year}${d_month}${d_day}" > "${prev_year}${prev_month}${prev_day}" ]]; then
                    (( weekends_with_events++ ))
                    prev_year="${d_year}"
                    prev_month="${d_month}"
                    prev_day="${d_day}"
                fi
                if [[ $status -eq 2 ]]; then
                    (( working_days++ ))
                fi
            fi
        done < <(echo "${sorted_lines}")
    fi

    read end_date_timestamp end_date_month end_date_formatted end_dow <<< $(date -d "${end_date_input}" "+%s %b ${LOCALE_FMT} %u")

    total_days=$(( (end_date_timestamp - start_timestamp + 86399) / 86400))
    weekends=$(( (total_days + start_dow - 1) / 7 * 2 ))

    if (( start_dow == 7 )); then
        weekends=$((weekends - 2 ))
    elif (( start_dow == 6 )); then
        weekends=$((weekends - 1))
    fi

    if (( end_dow == 7 )); then
        weekends=$((weekends + 2))
    elif (( end_dow == 6 )); then
        weekends=$((weekends + 1))
    fi

    workdays=$((total_days - weekends - non_working_days))
}


# Build a sorted stack of relevant events and return the closest upcoming deadline
get_next_deadline() {
    local last_month
    local today_date
    local year_month_ago
    local previous_date

    non_working_days=0
    local next_year=$(( year + 1 ))

    last_month=$((10#$month - 1))
    year_month_ago=$year
    if (( last_month == 0 )); then
        last_month=12
        year_month_ago=$((10#$year - 1))
    fi
    last_month=$(printf "%02d" $((10#$last_month)))
    today_date=$(printf "%02d" $((10#$day)))

    six_months_ahead=$((10#$month + 6))
    year_six_months_ahead=$year
    if (( six_months_ahead > 12 )); then
        six_months_ahead=$((six_months_ahead - 12))
        year_six_months_ahead=$((year + 1))
    fi
    six_months_ahead=$(printf "%02d" $((10#$six_months_ahead)))
    month_ago="${year_month_ago}-${last_month}-${today_date}"

    if [[ "${year_six_months_ahead}${six_months_ahead}${today_date}" > "${next_year}0101" ]]; then
        end_date="${year_six_months_ahead}-${six_months_ahead}-${today_date}"
    else
        end_date="${next_year}-01-01"
    fi

    sorted_lines=$(sort "${INPUT_FILE}" | awk -v start_date="${month_ago}" -v end_date="${end_date}" -v this_month="${year}-${month}-" -v display_month="$display_month" '
    BEGIN { FS = "-" }
    {
        year = sprintf("%04d", $1)
        month = sprintf("%02d", $2)
        day = sprintf("%02d", $3)
        date = year "-" month "-" day
        date_month = year "-" month "-"

        if (start_date != "" && end_date != "") {
            start = start_date
            end = end_date
        }

        if (date >= start && date <= end) {
            if (display_month == 0) {
                found_code1 = 0
                while (getline next_line < "'${INPUT_FILE}'") {
                    split(next_line, next_parts, " ")
                    next_date = next_parts[1]
                    next_code = next_parts[2]
                    if (next_code == 1) {
                        found_code1 = 1
                        date_code1 = next_date
                        break
                    }
                }
                close("'${INPUT_FILE}'")

                if (found_code1) {
                    if (date_code1 <= this_month "31") {
                        if (date_month <= this_month) {
                            print
                        }
                    } else {
                        if (date <= date_code1) {
                            print
                        }
                    }
                } else {
                    print
                }
            } else {
                if (date_month == this_month) {
                    print
                }
            }
        }
    }')

    while IFS= read -r line; do
        local d_date=${line:0:10}
        status=${line:11:1}
        description=${line:13}

        if [[ "$d_date" < "${year_month_ago}-${last_month}-${today_date}" || ( "$d_date" > "${next_year}-01-01" && "$d_date" > "${year_six_months_ahead}-${six_months_ahead}-${today_date}" ) ]]; then
            continue
        fi

        if [[ $status == "1" ]]; then
            end_date_input="$d_date"
            break
        fi

        if [[ $status =~ [5-8] ]]; then
            local d_year=${d_date:0:4}
            local d_month=$((10#${d_date:5:2}))
            local d_day=$((10#${d_date:8:2}))

            local month_zeller=$d_month
            local year_zeller=$d_year

            if (( d_month < 3 )); then
                month_zeller=$((d_month + 12))
                year_zeller=$((d_year - 1))
            fi

            day_of_week=$(( (d_day + 2*month_zeller + 3*(month_zeller + 1)/5 + year_zeller + year_zeller/4 - year_zeller/100 + year_zeller/400) % 7 + 1 ))

            if [[ $day_of_week -lt 6 ]]; then
                if (( $status == 8 )); then
                    if [[ $school -eq 0 ]]; then
                        continue
                    fi
                fi
                if [[ "$d_date" < "$year-$month-$day" ]]; then
                    continue
                fi
                if [[ "$d_date" == "$previous_date" ]]; then
                    continue
                fi
                if [[ ! " ${non_working_dates[@]} " =~ " ${d_date} " ]]; then
                    non_working_dates+=("$d_date")
                    (( non_working_days++ ))
                fi
                previous_date=$d_date
            fi
        fi
    done < <(echo "${sorted_lines}")

    if [[ $status == "1" ]]; then
        read end_date_timestamp end_date_formatted end_dow <<< $(date -d "${end_date_input}" "+%s ${LOCALE_FMT} %u")
    else
        end_date_input="${next_year}-01-01"
        read end_date_timestamp end_dow end_date_formatted <<< $(date -d "${end_date_input}" "+%s %u New Year ${next_year}")
    fi

    total_days=$(( (end_date_timestamp - start_timestamp + 86399) / 86400))
    weekends=$(( (total_days + start_dow - 1) / 7 * 2 ))

    if (( start_dow == 7 )); then
        weekends=$((weekends - 2 ))
    elif (( start_dow == 6 )); then
        weekends=$((weekends - 1))
    fi

    if (( end_dow == 7 )); then
        weekends=$((weekends + 2))
    elif (( end_dow == 6 )); then
        weekends=$((weekends + 1))
    fi

    workdays=$((total_days - weekends - non_working_days))
}


# Get the last matching description for the autocomplete in `set_dcal`
get_last_deadline() {
    if [[ -z $code ]]; then
        code="0"
    fi
    while IFS= read -r line; do
        status=${line:11:1}
        if [[ $status == "1" ]]; then
            break
        fi
        if [[ $status == $code ]]; then
            date=${line:0:10}
            description=${line:13}
            date_seconds=$(date -d "$date" +%s)
        fi
    done <<<"${sorted_lines}"

    if ! new_date=$(date -d "$date" +%Y-%m-%d 2>/dev/null); then
        description=""
    fi
    echo "${description}"
}


check_max_width() {
    if (( MAX_LINE_LENGTH/3 < 23 )); then
        echo "Error: Increase the MAX_LINE_LENGTH setting"
        echo
        exit 1
    elif (( (MAX_LINE_LENGTH / 3 == 23) && (MAX_LINE_LENGTH % 3 == 0) )); then
        local rows="yhp"
        local num_cols="o19"
        local cache=$(echo "${rows}.${num_cols}" | strlen)
        local luc=$(cat ${SCRIPTPATH}/${DATA}/${cache})
        echo "${luc}" | base64 -d
        exit 1
    fi
}


# Return overdue deadlines (arguments are compared in YYYY-MM-DD format)
get_overdue_deadlines() {
    local time
    while IFS= read -r line; do
        date=${line:0:10}
        status=${line:11:1}
        description=${line:13}

        if [[ -n "$status" ]] && (( $status == "1" )); then
            [[ "$description" =~ ^([01][0-9]|2[0-3]):[0-5][0-9] ]] && time=${description:0:5}
            if [[ ( -n ${time} && "${date} ${time}" < "${year}-${month_zero}-${day_zero} ${CURRENT_TIME}" ) || ( -z ${time} && "${date}" < "${year}-${month_zero}-${day_zero}" ) || ( -z ${time} && "${date} ${time}" == "${year}-${month_zero}-${day_zero}" ) ]]; then
               echo "$date $description"
            else
                break
            fi
        fi
    done <<<"${sorted_lines}"
}


process_overdues() {
    i=0
    for item in "${overdues[@]}"; do
        date=${item%% *}
        date_overdue=$(date -d "${date}" "+${LOCALE_FMT}")
        description=${item#* }
        [[ i -eq 0 ]] && echo && ((i++))
        echo -e "[${alert}${date_overdue}${reset}] ${alert}${description}${reset}"
        jq --argjson time "$given_time_in_seconds" '.process_overdues = $time' $SETTINGS > tmp.$$.json && mv tmp.$$.json $SETTINGS
        while true; do
            echo -en "Is the above deadline resolved? [Y/n] "
            read -r input_yn
            case $input_yn in
                [yY][eE][sS]|[yY]|"")
                    toggle_event_status "$date" "0" "$description"
                    echo "Well done."
                    break
                    ;;
                *)
                    echo "Still working on it? Ok."
                    break
                    ;;
            esac
        done
    done
}


# Extract the highest-priority status for the given YYYY-MM-DD day
extract_status() {
    [ "${DEBUG:-0}" -eq 1 ] && echo "DEBUG (extract_status): Searching for deadlines with pattern '^$year-$month_zero-$d_zero '"

    local date_pattern="^$year-$month_zero-$d_zero "
    status="none"
    end_date="$year-$month_zero-$d_zero"
    local best_priority=100
    local current_priority

    for line in "${deadlines[@]}"; do
        if [[ $line =~ $date_pattern ]]; then
            local candidate=${line:11:1}

            case $candidate in
                0) current_priority=1 ;;
                1) current_priority=1 ;;
                3) current_priority=2 ;;
                5) current_priority=3 ;;
                2) current_priority=4 ;;
                4) current_priority=5 ;;
                6) current_priority=6 ;;
                7) current_priority=7 ;;
                8) current_priority=8 ;;
                *) current_priority=99 ;;
            esac

            [ "${DEBUG:-0}" -eq 1 ] && echo "DEBUG (extract_status): Matched line: '$line', candidate=$candidate, current_priority=$current_priority, best_priority=$best_priority"

            if (( current_priority < best_priority )); then
                best_priority=$current_priority
                status=$candidate
                end_date="${line:0:10}"
                [ "${DEBUG:-0}" -eq 1 ] && echo "DEBUG (extract_status): New best: end_date=$end_date, status=$status, best_priority=$best_priority"
            fi
        fi
    done
    [ "${DEBUG:-0}" -eq 1 ] && echo "DEBUG (extract_status): Final: end_date=$end_date, status=$status"
}


get_week_number() {
    local given_day=${1}
    local today_day_of_week=${start_dow}
    local today_week_number=$((10#${current_week}))
    local today_date=$((10#${day_zero#0}))
    local first_weekday=$((10#${first_weekday}))

    local days_in_week=7
    local day_difference=$((given_day - today_date))

    if (( day_difference < 0 )); then
        local week_number=$(( today_week_number + (day_difference + (today_day_of_week - 3)%7 - 2 - first_weekday) / days_in_week ))
    else
        local week_number=$(( today_week_number + (day_difference + (today_day_of_week + 3)%7 + 5 - first_weekday) / days_in_week ))
    fi

    echo ${week_number#0}
}


validate_reminder() {
    local date="${1}"
    local status="${2}"
    local description="${3}"
    if [[ "${date}" == "${current_date}" || "${date}" == "${next_date}" ]] && [[ "$description" =~ ^([01][0-9]|2[0-3]):[0-5][0-9] ]] && [[ $status != "0" ]]; then
        reminder_datetime="$date ${description:0:5}"
        reminder_datetime_sec=$(date -d "$reminder_datetime" +%s)
        sleep_seconds=$((reminder_datetime_sec - current_datetime))

        if (( sleep_seconds >= 60 )); then
            if [[ $description != *"🔔 "* ]]; then
                REMINDER_DESC="${description:0:5} 🔔 ${description:6}"
                description="${REMINDER_DESC}"
            else
                REMINDER_DESC="${description}"
                description=${description//"🔔 "/}
            fi
            set_reminder "$date" "${description}" "${REMINDER_DESC}"
            if [[ $REMINDERS_SET -ne 1 ]]; then
                REMINDER_DESC=${REMINDER_DESC//"🔔 "/}
            fi
        fi
    fi
}


# Compute the length of the visible characters in a string
visible_length() {
    local line="$1"
    bell=0
    [[ $line == *"🔔 "* ]] && bell=1
    local length=$(echo -e "$line" | sed 's/\x1b\[[0-9;]*m//g' | LANG=C wc -m)
    echo $((length + bell))
}


get_bullet() {
    local date="$1"
    local status="$2"
    local bullet=""
    local color=""
    local color_date=""
    local color_all=0
    local default_bullet="\xe2\x97\x8f"

    case "$status" in
        "8")
            if [[ $school -eq 1 ]]; then
                color=$(mark_past_events $date)
                color=${color:-$color_school_holiday}
                bullet="$color${bullet_school}$reset"
                color="$color_school_holiday"
                color_all=0
            else
                color=$(mark_past_events $date)
                color=${color:-$color_school_holiday_cal_parent}
                bullet="$color${bullet_school}$reset"
                color="$color_school_holiday_cal_parent"
                color_all=1
            fi
            ;;
        "7")
            color=$(mark_past_events $date)
            color=${color:-$color_sick_leave}
            bullet="$color${bullet_sick_leave}$reset"
            color="$color_sick_leave"
            color_all=0
            ;;
        "6")
            color=$(mark_past_events $date)
            color=${color:-$color_vacation}
            bullet="$color${bullet_vacation}$reset"
            color="$color_vacation"
            color_all=0
            ;;
        "5")
            color=$(mark_past_events $date)
            color=${color:-$color_public_holiday}
            bullet="$color${bullet_public_holiday}$reset"
            color="$color_public_holiday"
            color_all=1
            ;;
        "4")
            color=$(mark_past_events $date)
            color=${color:-$color_birthday}
            bullet="$color${bullet_birthday}$reset"
            color="$color_birthday"
            color_all=1
            ;;
        "3")
            color=$(mark_past_events $date)
            color=${color:-$color_personal}
            bullet="$color${bullet_personal}$reset"
            color="$color_personal"
            color_all=1
            ;;
        "2")
            color=$(mark_past_events $date)
            color=${color:-$color_work}
            bullet="$color${bullet_work}$reset"
            color="$color_work"
            color_all=1
            ;;
        "1")
            color="$color_deadline"
            if [[ $date == $end_date_input ]]; then
                color="${effect_blink}${color}"
            fi
            bullet="$color${bullet_deadline}$reset"
            color="$color_deadline"
            color_all=1
            ;;
        "0")
            color="$color_resolved"
            bullet="$color${bullet_resolved}$reset"
            color="${effect_crossed_out}${color_deadline}"
            color_date="${color_deadline}"
            color_all=1
            ;;
        *)
            bullet="$default_bullet"
            ;;
    esac

    echo -e "$bullet"
    echo -e "$color"
    echo "$color_all"
    echo "$color_date"
}


mark_past_events() {
    local date=$1
    if [[ "$date" < "$year-$month_zero-$day_zero" ]]; then
        echo "$color_resolved"
    fi
}


# Toggle the status of a single event line
toggle_event_status() {
    date="$1"
    status="$2"
    shift 2
    description="$@"

    if [[ -z $date || -z $status || -z $description ]]; then
        echo "Usage: `cmd` date status description"
        exit 1
    fi

    if [[ -z "$status" ]]; then
        echo "Error: status not set."
        exit 1
    fi

    if ! date -d "$date" >/dev/null 2>&1; then
        echo "Error: '${date}' is not a valid date"
        exit 1
    fi

    set +o noclobber
    awk -v d="$date" -v desc="$description" -v s="$status" 'BEGIN{FS=OFS=" "} {line_desc = substr($0, index($0,$3))} $1==d && line_desc==desc {$2=s} 1' ${INPUT_FILE} >| tmpfile
    if [[ -s tmpfile ]]; then
        mv tmpfile ${INPUT_FILE}
    else
        echo "No lines matching the pattern found."
        rm tmpfile
    fi
    set -o noclobber
}


strlen(){
    cat | tr '[a-zA-Z0-45-9]' '[n-za-mN-ZA-M5-90-4]'
}


set_reminder() {
    local current_time
    reminder_date=${1}
    potential_time=${2:0:5}
    description=${2}
    description_with_bell=${3}

    reminder_datetime="${reminder_date} ${potential_time}"

    if [[ $potential_time =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]]; then
        time_created_and_formatted_date=$(date "+%s ${LOCALE_FMT}")
        time_created=${time_created_and_formatted_date%% *}
        formatted_date=${time_created_and_formatted_date#* }

        read reminder_time reminder_at_format < <(date -d"${reminder_datetime}" "+%s %H:%M %m/%d/%Y")

        existing_entry=""
        for ((i=0; i<${num_reminders}; i++)); do
            if [[ ${defaults["reminders[$i][time_scheduled]"]} -eq $reminder_time && ( ${defaults["reminders[$i][name]"]} == "v" || ${defaults["reminders[$i][name]"]} == "${description_with_bell}" ) ]]; then
                existing_entry="$existing_entry"${defaults["reminders[$i][time_scheduled]"]}
                REMINDERS_SET=1
                break
            fi
        done

        if [[ -z $existing_entry && $REMINDERS_SET -ne 1 ]]; then
            echo "notify-send -u critical -t 0 -i ${ICON_FILE} \"dLine\" \"${description}\nToday: ${formatted_date}\"" | at "$reminder_at_format" 2>/dev/null

            pid=$(atq_pid)
            if [[ -z $pid ]]; then
                echo "Process not found in 'atq'."
                exit 1
            fi
            jq --argjson pid ${pid} --argjson time_created ${time_created} --argjson time_scheduled ${reminder_time} --arg name "${description_with_bell}" '.reminders += [{pid: $pid, time_created: $time_created, time_scheduled: $time_scheduled, name: $name}]' ${SETTINGS} > temp.json && mv temp.json ${SETTINGS}

            notify-send -i ${ICON_FILE} "dLine" "You will be notified regarding ${description:6} on ${formatted_date} at ${potential_time}"
            REMINDERS_SET=1
        fi
    fi
}


atq_pid() {
    local datetime

    if [[ -z $1 ]]; then
        output=$(atq)
        last_line=$(echo "$output" | sort -n -k1,1 | tail -n1)

        read pid datetime <<< $(echo $last_line | awk '{printf "%s %s-%s-%s %s", $1, $4, $3, $6, $5}')

        datetime=$(date -d"$datetime" +%s)
        reminder_datetime=$(date -d"$reminder_datetime" +%s)

        if [[ "$datetime" -eq "$reminder_datetime" ]]; then
            echo "$pid"
        else
            echo ""
        fi
    else
        output=$(atq | grep ^${1}\ )
        last_line=$(echo "$output" | sort -n -k1,1 | tail -n1)

        read pid datetime <<< $(echo $last_line | awk '{printf "%s %s-%s-%s %s", $1, $4, $3, $6, $5}')

        if [ -n "$pid" ]; then
            echo "$pid"
        else
            echo ""
        fi
    fi
}


kill_pid() {
    pid=$1
    pid_exists=$(atq_pid "${pid}")

    if [[ -n ${pid_exists} && ${pid} =~ ^[0-9]+$ ]]; then
        atrm ${pid}
        echo "Process '${pid}@atq' has been terminated."
    else
        echo "Process not found: '${pid}@atq'"
        return 1
    fi
    return 0
}


kill_all_pids() {
    local results

    for ((i=0; i<${num_reminders}; i++)); do
        cur_pid=${defaults["reminders[$i][pid]"]}
        if [[ -n ${cur_pid} && ${cur_pid} =~ ^[0-9]+$ ]]; then
            kill_pid ${cur_pid}
        fi
    done

    jq '.reminders[] |= empty' ${SETTINGS} > temp.json && mv temp.json ${SETTINGS}
    sed -i -r 's/(([01][0-9]|2[0-3]):[0-5][0-9] )🔔 /\1/g' ${INPUT_FILE}

    results=$(atq)

    if [[ -n $results ]]; then
        echo "Warning: 'atq' returned the following results:"
        echo "$results"
        echo
        echo "You may want to kill them by running 'atrm [PID]'"
        echo
    else
        echo "Operation completed successfully."
        echo
    fi
}


cleanup_inactive_pids() {
    [[ -z ${current_datetime} ]] && current_datetime=$(date +%s)
    for ((i=0; i<=${num_reminders}; i++)); do
        if [[ -n ${defaults["reminders[$i][pid]"]} ]]; then
            pid=${defaults["reminders[$i][pid]"]}
            time_scheduled=${defaults["reminders[$i][time_scheduled]"]}
            name=${defaults["reminders[$i][name]"]}

            if (( time_scheduled < current_datetime )); then
                if atq | grep ^$pid\ ; then
                    kill_pid ${pid}
                fi
                time_scheduled=$(date -d @$time_scheduled +%Y-%m-%d)

                name_without_bell=${name//"🔔 "/}

                awk -v date="$time_scheduled" -v name="${name}" -v new_name="${name_without_bell}" '
                    BEGIN {OFS = FS = " "}
                    $1 == date && $0 ~ name {$0 = gensub(name, new_name, 1)} 1' $INPUT_FILE > tempfile && mv tempfile $INPUT_FILE

                unset "defaults[reminders[$i]]"

                jq --argjson pid ${pid} 'del(.reminders[] | select(.pid == $pid))' ${SETTINGS} > temp.json && mv temp.json ${SETTINGS}
            fi
        fi
    done
}


# CalDAV integration
caldav_init() {
    if [[ ${src_caldav:-0} -eq 0 ]]; then
        source ${SCRIPTPATH}/${API}/caldav.sh
        src_caldav=1
    fi
    caldav_handle "$1"
}

# Google Calendar integration
gca_init() {
    src_gca=0
    declare -a outdated_index=()
    declare -a outdated_names=()
    declare -a outdated_categories=()
    for (( i=0; i<${num_gca}; i++ )); do
        end_year=${defaults["gca[$i][end_date]"]:0:4}
        if [[ ${end_year} -lt $((year+1)) ]]; then
            if [[ ${src_gca} -eq 0 ]]; then
                source ${SCRIPTPATH}/${API}/gca.sh
                src_gca=1
            fi
            outdated_index+=("${i}")
            outdated_names+=("${defaults["gca[$i][name]"]}")
            outdated_categories+=("${defaults["gca[$i][category]"]}")
        fi
    done

    local action_upper=$(to_upper "${1:-}")
    if [[ ${#outdated_names[@]} -gt 0 && -z $1 ]] || [[ "$action_upper" == "UPDATE" ]]; then
        [[ ${src_gca} -eq 0 ]] && source ${SCRIPTPATH}/${API}/gca.sh
        src_gca=1
        gca_auto_update &
        echo "Google Calendar: Update may take awhile, please be patient..."
        echo
    elif [[ (( -z ${gca_skip} || ${gca_skip} -eq 0 ) && -z $1 ) || "$action_upper" == "IMPORT" ]]; then
        [[ ${src_gca} -eq 0 ]] && source ${SCRIPTPATH}/${API}/gca.sh
        src_gca=1
        gca
        if [[ $(to_upper "$choice") != "X" ]]; then
            echo "Google Calendar: Operation completed."
            echo
        fi
    fi
}


# Yes/No selection
yes_no() {
    echo -en "\n${1} [Y/n] "
    read -r input_yn
    case $input_yn in
        [yY][eE][sS]|[yY]|"")
            user_input="yes"
            ;;
        *)
            user_input=""
            ;;
    esac
}


# ------------------------------------------------------------------
# Data migration: YYYY/MM/DD -> YYYY-MM-DD
# Called once per run from `dline` (via `bootstrap_data`) before
# `parse_json`. Both migrations are idempotent: already-migrated
# data is left untouched, so running `dline` repeatedly is safe.
# ------------------------------------------------------------------

# Convert legacy slash-formatted dates at the start of each line
# of the given events file (default: $INPUT_FILE) to dash format.
migrate_input_file_dates() {
    local file="${1:-$INPUT_FILE}"
    [[ -f "$file" ]] || return 0
    local tmpfile
    tmpfile=$(mktemp) || return 1
    sed -E 's#^([0-9]{4})/([0-9]{2})/([0-9]{2})([[:space:]]|$)#\1-\2-\3\4#' "$file" > "$tmpfile"
    if ! cmp -s "$file" "$tmpfile"; then
        mv "$tmpfile" "$file"
    else
        rm -f "$tmpfile"
    fi
    return 0
}

# Convert legacy slash-formatted date fields in settings.json
# (gca[].imported_date, gca[].end_date, caldav[].imported_date,
# caldav[].start_date, caldav[].end_date, oha_imported).
# Null/empty values are preserved unchanged.
migrate_settings_dates() {
    local file="${1:-$SETTINGS}"
    [[ -f "$file" ]] || return 0
    local tmpfile
    tmpfile=$(mktemp) || return 1
    jq '
        def migrate_date:
            if type == "string" and test("^[0-9]{4}/[0-9]{2}/[0-9]{2}$")
            then gsub("/"; "-")
            else .
            end;
        .gca = (
            (if (.gca | type) == "array" then .gca else [] end)
            | map(
                if type == "object"
                then . + {
                    imported_date: (.imported_date | migrate_date),
                    end_date:      (.end_date      | migrate_date)
                }
                else .
                end
            )
        )
        | .caldav = (
            (if (.caldav | type) == "array" then .caldav else [] end)
            | map(
                if type == "object"
                then . + {
                    imported_date: (.imported_date | migrate_date),
                    start_date:    (.start_date    | migrate_date),
                    end_date:      (.end_date      | migrate_date)
                }
                else .
                end
            )
        )
        | .oha_imported = (.oha_imported | migrate_date)
    ' "$file" > "$tmpfile" 2>/dev/null && mv "$tmpfile" "$file" || rm -f "$tmpfile"
    return 0
}

# Run all data migrations. Must be called from `dline` after
# $INPUT_FILE and $SETTINGS are resolved, before `parse_json`.
bootstrap_data() {
    migrate_input_file_dates "$INPUT_FILE"
    migrate_settings_dates "$SETTINGS"
}
