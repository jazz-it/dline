#!/usr/bin/env bash
# src/api/oha.sh

if ! type to_upper >/dev/null 2>&1; then
    SCRIPT_DIR="$(cd -- "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd -P)"
    source "${SCRIPT_DIR}/../lib/shell_compat.sh"
fi

# Define the URLs
URL_countries="https://openholidaysapi.org/Countries"
URL_languages="https://openholidaysapi.org/Languages"
URL_subdivisions="https://openholidaysapi.org/Subdivisions?countryIsoCode=" # ${key}

# Per-user cache directory (mode 700) used to store API responses.
# Falls back to ${TMPDIR:-/tmp} with the current UID appended.
OHA_CACHE_DIR="${TMPDIR:-/tmp}/dline-OHA-${UID:-0}"
if [[ ! -d "$OHA_CACHE_DIR" ]]; then
    mkdir -p "$OHA_CACHE_DIR" 2>/dev/null && chmod 700 "$OHA_CACHE_DIR" 2>/dev/null
fi
TMP_FILE_COUNTRIES="$OHA_CACHE_DIR/countries.json"
TMP_FILE_LANGUAGES="$OHA_CACHE_DIR/languages.json"
REFRESH_PERIOD=$((60*60*24*30*12))  # 12 months in seconds


delete_oha() {
    # Delete all instances of imported entries from OpenHolidaysAPI
    if delete_line " #oh$"; then
        reset_oha_logs
    fi
}


# Reset all OHA-related fields in settings.json to empty strings.
# Used only when the user explicitly deletes the OHA data.
reset_oha_logs() {
    local tmpfile
    tmpfile=$(mktemp) || return 1
    if jq '.oha_imported = "" | .oha_country_iso = "" | .oha_language_iso = "" | .oha_subdivision_iso = ""' \
        "$SETTINGS" > "$tmpfile"; then
        mv "$tmpfile" "$SETTINGS"
    else
        rm -f "$tmpfile"
        return 1
    fi
}


input_language() {
    # Get the available languages for the selected key from the countries data
    official_languages=$(echo "$content_countries" | jq -r --arg key "$key" '.[] | select(.isoCode==$key) | .officialLanguages[]')

    language_options=()
    language_options+=("EN English")

    for language_key in $official_languages; do
        if [ "$language_key" != "EN" ]; then
            language_name=$(echo "$content_languages" | jq -r --arg key "$language_key" '.[] | select(.isoCode==$key) | .name[] | select(.language=="EN") | .text')
            language_options+=("${language_key} ${language_name}")
        fi
    done

    echo "Available Languages:"
    for line in "${language_options[@]}"; do
        language_key=$(echo "${line}" | cut -d' ' -f1)
        language_name=$(echo "${line}" | cut -d' ' -f2-)
        echo -e " [${yellow}${language_key}${reset}] ${language_name}"
    done

    valid=false
    echo

    while [ "$valid" = false ]; do
        read -r -p "Please choose a language from the list above (enter the value in square brackets): " language_key
        language_key=$(to_upper "$language_key")

        for line in "${language_options[@]}"; do
            language_isoCode=$(echo "${line}" | cut -d' ' -f1)
            language_name=$(echo "${line}" | cut -d' ' -f2-)
            if [[ $(to_upper "$language_isoCode") == "$language_key" ]]; then
                echo "▸▸▸ Selected: ${language_name}"
                echo
                valid=true
                break
            fi
        done

        if [ "$valid" = false ]; then
            echo "Invalid selection. Please enter a language code from the list."
            echo
        fi
    done
}


input_country() {
    keys=$(echo "${content_countries}" | jq -r '.[] | "\(.isoCode) \(.name[] | select(.language=="EN") .text)"')
    keys+=$(echo -e "\nX Other (Not listed)")

    echo "Available countries:"
    while IFS= read -r line; do
        key=$(echo "${line}" | cut -d' ' -f1)
        name=$(echo "${line}" | cut -d' ' -f2-)
        echo -e " [${yellow}${key}${reset}]\t${name}"
    done <<< "$keys"

    valid=false
    echo

    while [ "$valid" = false ]; do
        read -r -p "Please choose a key from the list above: " key
        key=$(to_upper "$key")

        while IFS= read -r line; do
            country_isoCode=$(echo "${line}" | cut -d' ' -f1)
            country_name=$(echo "${line}" | cut -d' ' -f2-)
            if [[ "$key" == $(to_upper "$country_isoCode") ]]; then
                echo "▸▸▸ Selected: ${country_name}"
                echo
                valid=true
                break
            fi
        done <<< "${keys}"
        if [ "$valid" = false ]; then
            echo "Invalid selection. Please enter a country code from the list."
            echo
        fi
    done
}

input_subdivisions() {
    URL_subdivisions+="${key}"
    TMP_FILE_SUBDIVISIONS="$OHA_CACHE_DIR/${key}_subdivisions.json"

    if ! fetch_data "$URL_subdivisions" "$TMP_FILE_SUBDIVISIONS"; then
        return 1
    fi

    content_subdivisions=$(cat "$TMP_FILE_SUBDIVISIONS")

    subdivisions=$(echo "$content_subdivisions" | jq -r --arg lang "$language_key" '.[] | "\(.isoCode) \(.shortName) \(.name[] | select(.language==$lang) .text)"')

    if [ -n "$subdivisions" ]; then
        echo "Available Subdivisions:"
        while IFS= read -r line; do
            isoCodeSubdivision=$(echo "${line}" | cut -d' ' -f1)
            subdivision=$(echo "${line}" | cut -d' ' -f2)
            name=$(echo "${line}" | cut -d' ' -f3-)
            echo -e " [${yellow}${subdivision}${reset}]\t${name}"
        done <<< "${subdivisions}"

        valid=false
        echo

        while [ "$valid" = false ]; do
            read -r -p "Please choose a subdivision from the list above: " subdivision
            subdivision=$(to_upper "$subdivision")

            while IFS= read -r line; do
                subdivision_isoCode=$(echo "${line}" | cut -d' ' -f1)
                subdivision_shortName=$(echo "${line}" | cut -d' ' -f2)
                subdivision_name=$(echo "${line}" | cut -d' ' -f3-)
                if [[ "$subdivision" == $(to_upper "$subdivision_shortName") ]]; then
                    echo "▸▸▸ Selected: ${subdivision_name}"
                    echo
                    valid=true
                    break
                fi
            done <<< "${subdivisions}"
            if [ "$valid" = false ]; then
                echo "Invalid selection. Please enter a subdivision code from the list."
                echo
            fi
        done
    fi
}


export_public_holiday() {
    URL_public_holiday="https://openholidaysapi.org/PublicHolidays?countryIsoCode=${key}&languageIsoCode=${language_key}&validFrom=${current_year}-01-01&validTo=${next2_year}-12-31"
    TMP_FILE_PUBLIC_HOLIDAY="$OHA_CACHE_DIR/${key}_${language_key}_${current_year}_public_holiday.json"

    if ! fetch_data "$URL_public_holiday" "$TMP_FILE_PUBLIC_HOLIDAY"; then
        echo "OpenHolidaysAPI: unable to fetch public holidays." >&2
        return 1
    fi

    content_public_holiday=$(cat "$TMP_FILE_PUBLIC_HOLIDAY")

    public_holidays=$(echo "$content_public_holiday" | jq -r --arg key "$key" --arg lang "$language_key" --arg sub "$subdivision" '.[] | select(.nationwide==true or (.subdivisions[]? | .shortName==$sub)) | "\(.startDate) \(.endDate) \(.name[] | select(.language==$lang) | .text)"')

    while IFS= read -r line; do
        start_date=$(echo "$line" | cut -d' ' -f1)
        end_date=$(echo "$line" | cut -d' ' -f2)
        name=$(echo "$line" | cut -d' ' -f3-)

        if [[ -z "$start_date" || -z "$end_date" || -z "$name" ]]; then
            continue
        fi

        # Skip impossible ranges (guards against API anomalies)
        if [[ "$start_date" > "$end_date" ]]; then
            continue
        fi

        # Multi-day holiday: expand into daily entries
        if [ "$start_date" != "$end_date" ]; then
            current_date="$start_date"
            while [ "$current_date" != "$end_date" ]; do
                escaped_name=$(escape_regex "$name")
                if ! grep -q "^${current_date} 5 ${escaped_name} #oh$" "$INPUT_FILE"; then
                    echo "${current_date} 5 $name #oh" >> "$INPUT_FILE"
                fi
                current_date=$(date -d "$current_date + 1 day" +%Y-%m-%d 2>/dev/null) || break
            done
        fi

        if ! grep -q "^${end_date} 5 $name #oh$" "$INPUT_FILE"; then
            echo "${end_date} 5 $name #oh" >> "$INPUT_FILE"
        fi
    done <<< "$public_holidays"
}


export_school_holiday() {
    subdivision_isoCode="$(echo "${subdivision_isoCode}"  | xargs)"
    if [[ -z "${subdivision_isoCode}" || "${subdivision_isoCode}" =~ ^0 ]]; then
        subdivision_isoCode="${oha_subdivision_iso}"
    fi
    language_isoCode="$(echo "${language_isoCode}" | xargs)"
    if [[ -z "${language_isoCode}" || "${language_isoCode}" =~ ^0 ]]; then
        language_isoCode="${oha_language_iso}"
    fi

    URL_school_holiday="https://openholidaysapi.org/SchoolHolidays?countryIsoCode=${key}&subdivisionCode=${subdivision_isoCode}&languageIsoCode=${language_isoCode}&validFrom=${current_year}-01-01&validTo=${next2_year}-12-31"
    TMP_FILE_SCHOOL_HOLIDAY="$OHA_CACHE_DIR/${key}_${subdivision_isoCode}_${language_isoCode}_${current_year}_school_holiday.json"

    if ! fetch_data "$URL_school_holiday" "$TMP_FILE_SCHOOL_HOLIDAY"; then
        echo "OpenHolidaysAPI: unable to fetch school holidays." >&2
        return 1
    fi

    content_school_holiday=$(cat "$TMP_FILE_SCHOOL_HOLIDAY")

    school_holidays=$(echo "$content_school_holiday" | jq -r --arg key "$key" --arg lang "$language_key" --arg sub "$subdivision" '.[] | select(.nationwide==true or (.subdivisions[]? | .shortName==$sub)) | "\(.startDate) \(.endDate) \(.name[] | select(.language==$lang) | .text)"')

    while IFS= read -r line; do
        start_date=$(echo "$line" | cut -d' ' -f1)
        end_date=$(echo "$line" | cut -d' ' -f2)
        name=$(echo "$line" | cut -d' ' -f3-)

        if [[ -z "$start_date" || -z "$end_date" || -z "$name" ]]; then
            continue
        fi

        if [[ "$start_date" > "$end_date" ]]; then
            continue
        fi

        if [ "$start_date" != "$end_date" ]; then
            current_date="$start_date"
            while [ "$current_date" != "$end_date" ]; do
                if ! grep -q "^${current_date} 8 $name #oh$" "$INPUT_FILE"; then
                    echo "${current_date} 8 $name #oh" >> "$INPUT_FILE"
                fi
                current_date=$(date -d "$current_date + 1 day" +%Y-%m-%d 2>/dev/null) || break
            done
        fi

        if ! grep -q "^${end_date} 8 $name #oh$" "$INPUT_FILE"; then
            echo "${end_date} 8 $name #oh" >> "$INPUT_FILE"
        fi
    done <<< "$school_holidays"
}


# Fetch data from a URL and save it to the cache file, refreshing it
# if it is missing or older than $REFRESH_PERIOD.
fetch_data() {
    local url=${1}
    local tmp_file=${2}

    if [[ ! -f "${tmp_file}" || $(($(date +%s) - $(date +%s -r "${tmp_file}"))) -gt $REFRESH_PERIOD ]]; then
        if ! curl -fsS --max-time 30 "${url}" -H "accept: text/json" >| "${tmp_file}"; then
            rm -f "${tmp_file}"
            return 1
        fi
    fi
    return 0
}


update_api_date_log() {
    if [[ -z "$current_date_dd" || "$current_date_dd" == "null" ]]; then
        echo "OpenHolidaysAPI ERROR: cannot update import log - date is empty or null."
        return 1
    fi
    local tmpfile
    tmpfile=$(mktemp) || return 1
    if jq --arg current_date_dd "$current_date_dd" '.oha_imported = $current_date_dd' "$SETTINGS" > "$tmpfile"; then
        mv "$tmpfile" "$SETTINGS"
    else
        rm -f "$tmpfile"
        return 1
    fi
}


update_oha_country_log() {
    local tmpfile
    tmpfile=$(mktemp) || return 1
    if jq --arg country_iso "$key" '.oha_country_iso = $country_iso' "$SETTINGS" > "$tmpfile"; then
        mv "$tmpfile" "$SETTINGS"
    else
        rm -f "$tmpfile"
        return 1
    fi
}


update_oha_language_log() {
    local tmpfile
    tmpfile=$(mktemp) || return 1
    if jq --arg language_iso "$language_key" '.oha_language_iso = $language_iso' "$SETTINGS" > "$tmpfile"; then
        mv "$tmpfile" "$SETTINGS"
    else
        rm -f "$tmpfile"
        return 1
    fi
}


update_oha_subdivision_log() {
    local tmpfile
    tmpfile=$(mktemp) || return 1
    if jq --arg subdivision_iso "$subdivision_isoCode" '.oha_subdivision_iso = $subdivision_iso' "$SETTINGS" > "$tmpfile"; then
        mv "$tmpfile" "$SETTINGS"
    else
        rm -f "$tmpfile"
        return 1
    fi
}


oha() {
    if ! fetch_data "${URL_countries}" "${TMP_FILE_COUNTRIES}"; then
        echo "OpenHolidaysAPI: unable to fetch the countries list." >&2
        return 1
    fi
    if ! fetch_data "${URL_languages}" "${TMP_FILE_LANGUAGES}"; then
        echo "OpenHolidaysAPI: unable to fetch the languages list." >&2
        return 1
    fi

    content_countries=$(cat "$TMP_FILE_COUNTRIES")
    content_languages=$(cat "$TMP_FILE_LANGUAGES")

    local action_upper=$(to_upper "${1:-}")
    oha_country_iso="$(echo "${oha_country_iso}" | xargs)"
    if [[ -z "${oha_country_iso}" || "${oha_country_iso}" =~ ^0 || "$action_upper" == "IMPORT" ]]; then
        input_country
        update_oha_country_log
    else
        key=$oha_country_iso
    fi
    if [[ $(to_upper "$key") == "X" ]]; then
        return 0
    fi
    oha_language_iso="$(echo "${oha_language_iso}" | xargs)"
    if [[ -z "${oha_language_iso}" || "${oha_language_iso}" =~ ^0 || "$action_upper" == "IMPORT" ]]; then
        input_language
        update_oha_language_log
    else
        language_key=$oha_language_iso
    fi
    oha_subdivision_iso="$(echo "${oha_subdivision_iso}" | xargs)"
    if [[ -z "${oha_subdivision_iso}" || "${oha_subdivision_iso}" =~ ^0 || "$action_upper" == "IMPORT" ]]; then
        input_subdivisions
        update_oha_subdivision_log
    else
        subdivision_isoCode=$oha_subdivision_iso
    fi
    export_public_holiday
    if [[ -z $@ ]]; then
        yes_no "Download school holidays for your region?"
    else
        yes_no "Download updates on school holidays for your region?"
    fi
    if [[ $user_input == "yes" ]]; then
        export_school_holiday
    fi
    if ! update_api_date_log; then
        echo "OpenHolidaysAPI: import completed, but the import date could not be recorded." >&2
    fi
    echo "OpenHolidaysAPI: Operation completed."
    echo
}
