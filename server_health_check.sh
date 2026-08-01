#! /usr/bin/env bash 

set -euo pipefail 

#------- Configiration & Glopal --------

LOG_FILE=$(mktemp /tmp/server_health_check.XXXXXXX)
readonly LOG_FILE

#------- HELPER FUNCYIONS --------

log_info() {
    echo "[INFO] : $1 " | tee -a "$LOG_FILE"
}
log_error() {
    echo "[ERROR] : $1"| tee -a "$LOG_FILE" >&2 
       }
usage_print(){
    echo "Usage: $0 -f <server_list_file> -u <remote_user>"
    echo " -f : path to the file containing the list of servers to check (one per line)"
    echo " -u : the remote SSH user to connect as"
    echo " -h : display this help massege"
}
cleanup() {
    echo "Cleaning up temprory file: $LOG_FILE"
    rm -f "$LOG_FILE"
}

trap cleanup EXIT INT TERM 

# ------ Remote Audit Logic -------
check_server(){
    local server="$1"
    local user="$2"

    log_info "Checking server: $server"

    ssh -n -o connectTimeout=5 "${user}@${server}" << 'EOF'
       echo "System Uptime:"
       uptime 
       echo "Disk Usage:(Root /)"
       df -h / | awk 'NR==2 {print " $5 " (" $3 "/" $2 ")" }' 
       echo "--- Memory Usage ---"
       free -m | awk 'NR==2 { printf "Used: %sMB / Total: %sMB (%.2f%%)\n", $3, $2, ($3/$2)*100 }'
       echo "--- Security (SSH) ---"
       AUTH_LOG="/var/log/auth.log"
       if [[ -f "$AUTH_LOG"]]; then
              count=$(grep -c "Failed password" "$AUTH_LOG")
              echo "Failed SSH login attempts: $count"
              else
                echo "Auth log file not found : $AUTH_LOG"
       fi
EOF
    echo "------- Finished checking server: $server -------"
}

#------ Main Logic --------
main() {
    local server_file=""
    local remote_user=""

    while getopts ":f:u:h" opt ; do
        case $opt in
            f) server_file="$OPTARG" ;;
            u) remote_user="$OPTARG" ;;
            h) usage_print; exit 0 ;;
            \?) Log_error "Invalid option : -$OPTARG"; usage_print; exit 1 ;;
            :) log_error "Option -$OPTARG requirs an argument"; usage_print; exit 1 ;;
        esac
    done 

if [[ -z "$server_file" || -z "$remote_user" ]]; then
     log_error " Missing required arguments"
        usage_print
        exit 1 
fi

if [[ ! -f "$server_file" ]]; then
    log_error "Server list file not found :$server_file"
    exit 1 
fi
declare -a servers=()
while IFS= read -r line; do
      if [[ -z "$line" || "$line" == \#* ]]; then 
           continue 
      fi
    servers+=("$line")
    done < "$server_file" 

if [[ ${#servers[@]} -eq 0 ]]; then 
    log_error "No servers found in the list file: $server_file"
    exit 1 
fi

log_info "Configuration valid. Starting server health checks..."
log_info "Found ${#servers[@]} servers to check."

for server_host in "${servers[@]}"; do
        check_server "$server_host" "$remote_user"
    done

 log_info "All server health checks completed."
}
main "$@"