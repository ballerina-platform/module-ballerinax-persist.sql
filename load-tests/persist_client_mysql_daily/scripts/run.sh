#!/bin/bash -e
# Runs every scenario of scenarios.tsv in turn and prints one PERF_RESULT line per scenario.
set -e
source base-scenario.sh

test_name="persist_client_mysql_daily"
users=60
duration=300
warmup=60
orders=100000

echo "Waiting for the service and the seeded database"
for i in $(seq 360); do
    code=$(curl -s --connect-timeout 5 --max-time 10 -o /dev/null -w '%{http_code}' "http://bal.perf.test/bare/get_by_key/1" || true)
    [[ "$code" == "200" ]] && break
    sleep 10
done
[[ "$code" == "200" ]] || { echo "The service did not become ready"; exit 1; }

mkdir -p "$resultsDir"
summary="$resultsDir/summary.csv"
header="Label,# Samples,Average,Median,90% Line,95% Line,99% Line,Min,Max,Error %,Throughput,Received KB/sec,Std. Dev.,Date,Payload,Users"
[[ -f "$summary" ]] || echo "$header" > "$summary"
declare -A throughput error_rate

while IFS=$'\t' read -r name method path body; do
    [[ -z "$name" ]] && continue
    # A scenario named name@count runs with that many users.
    scenario_users="$users"
    if [[ "$name" == *@* ]]; then
        scenario_users="${name##*@}"
        name="${name%@*}"
    fi
    echo "-------- $name --------"
    jtl="$resultsDir/$name.jtl"
    rm -f "$jtl"
    jmeter -n -t "$scriptsDir/request.jmx" -l "$jtl" -Jusers="$scenario_users" -Jduration="$duration" -JrampUpPeriod=30 \
        -Jhost=bal.perf.test -Jport=80 -Jprotocol=http -Jmethod="$method" \
        -Jpath="${path//ORDERS/$orders}" -Jbody="${body//ORDERS/$orders}" \
        -Jjmeter.save.saveservice.output_format=csv -Jjmeter.save.saveservice.print_field_names=true \
        -Jsampleresult.timestamp.start=true
    # The samples are sorted by elapsed time with sort, since the awk of the JMeter image has no asort.
    row=$(awk -F',' -v warmup="$warmup" '
        NR == 1 { for (i = 1; i <= NF; i++) col[$i] = i; next }
        first == "" { first = $col["timeStamp"] }
        $col["timeStamp"] - first < warmup * 1000 { next }
        { print $col["elapsed"] "," $col["timeStamp"] "," $col["bytes"] "," $col["success"] }' "$jtl" |
        sort -t',' -k1,1n | awk -F',' '
        function at(q,  i) { i = int(n * q); return i < 1 ? 1 : i }
        {
            n++; t = $1; sum += t; sumsq += t * t; times[n] = t; bytes += $3
            if (start == "" || $2 < start) start = $2
            if ($2 + $1 > last) last = $2 + $1
            if ($4 != "true") errors++
        }
        END {
            if (n == 0) { print "0,0,0,0,0,0,0,0,100.00%,0,0,0"; exit }
            span = (last - start) / 1000; if (span <= 0) span = 1
            avg = sum / n; sd = sqrt(sumsq / n - avg * avg)
            printf "%d,%.0f,%d,%d,%d,%d,%d,%d,%.2f%%,%.1f,%.1f,%.2f", n, avg, times[at(0.5)], times[at(0.9)],
                times[at(0.95)], times[at(0.99)], times[1], times[n], 100 * errors / n, n / span,
                bytes / 1024 / span, sd
        }')
    echo "$name,$row,$(date +%s),0,$scenario_users" >> "$summary"
    echo "PERF_RESULT,$test_name,$name,$scenario_users,$row"
    error_rate[$name]=$(cut -d',' -f9 <<< "$row" | tr -d '%')
    throughput[$name]=$(cut -d',' -f10 <<< "$row")
    rm -f "$jtl"
done < "$scriptsDir/scenarios.tsv"

# A scenario fails the check when its req/s is below half of its baseline or more than 0.1% of its requests fail.
# Half leaves room for the run-to-run spread between clusters. The last summary row gives the share of failed
# scenarios as its error rate, which is the figure the load-test framework reports for the test.
baselines="$scriptsDir/baselines.tsv"
if [[ -f "$baselines" ]]; then
    checked=0
    failed=0
    while IFS=$'\t' read -r name baseline; do
        if [[ -z "$name" || "$name" == \#* ]]; then
            continue
        fi
        checked=$((checked + 1))
        verdict=$(awk -v r="${throughput[$name]:-0}" -v b="$baseline" -v e="${error_rate[$name]:-100}" \
            'BEGIN { print (r < b / 2 || e > 0.1) ? "FAIL" : "OK" }')
        if [[ "$verdict" == "FAIL" ]]; then
            failed=$((failed + 1))
        fi
        echo "BASELINE_CHECK,$test_name,$name,${throughput[$name]:-0},$baseline,${error_rate[$name]:-100}%,$verdict"
    done < "$baselines"
    share=$(awk -v f="$failed" -v c="$checked" 'BEGIN { printf "%.2f", c ? 100 * f / c : 100 }')
    echo "baseline_check,$checked,0,0,0,0,0,0,0,$share%,0,0,0,$(date +%s),0,$users" >> "$summary"
    echo "BASELINE_CHECK,$test_name,$failed of $checked scenarios failed"
fi
