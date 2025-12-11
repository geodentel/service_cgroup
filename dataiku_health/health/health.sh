#!/bin/bash
set -x
# Configuracion de servicios
ENABLE_HEALTH01=true   # cada minuto
ENABLE_HEALTH02=true   # cada 8 horas

# Verificar que exista health.cfg
if [ ! -f /dataiku/app_scripts/dataiku_health/health/health.cfg ]; then
    echo "Error: health.cfg no encontrado" >&2
    exit 1
fi

# Crear logs
log_message() {
    local level="$1"
    local message="$2"
    local log_file="/dataiku/app_scripts/dataiku_health/health/health_main.log"
    echo "$level: $message at $(date)" >> "$log_file"
}

# Codigo de retorno global
HEALTH_STATUS=0

########################################
# 1) Ejecutar health01.sh
########################################
if [ "$ENABLE_HEALTH01" = "true" ]; then
    STATE_FILE="/dataiku/app_scripts/dataiku_health/health01/.last_run"
    INTERVAL_SEC=$((1 * 60))   # cada minuto

    now_ts=$(date +%s)
    run_health01=false

    if [ ! -f "$STATE_FILE" ]; then
        # Nunca se ha ejecutado health01.sh
        run_health01=true
    else
        last_ts=$(cat "$STATE_FILE" 2>/dev/null || echo 0)
        diff=$((now_ts - last_ts))
        if [ "$diff" -ge "$INTERVAL_SEC" ]; then
            run_health01=true
        fi
    fi

    if $run_health01; then
        log_message "INFO" "Ejecutando health01.sh"
        /bin/bash /dataiku/app_scripts/dataiku_health/health01/health01.sh
        rc1=$?

        if [ $rc1 -ne 0 ]; then
            log_message "ERROR" "health01.sh falló (exit code $rc1)"
            HEALTH_STATUS=1
        else
            log_message "INFO" "health01.sh terminó correctamente, actualizando timestamp"
            echo "$now_ts" > "$STATE_FILE"
        fi
    else
        log_message "INFO" "Saltando health01.sh (aún no pasan 5 minutos desde la última ejecución)"
    fi
else
    log_message "INFO" "health01.sh no ejecutado (deshabilitado en health.sh)"
fi

########################################
# 2) Ejecutar health02.sh
########################################
if [ "$ENABLE_HEALTH02" = "true" ]; then
    STATE_FILE="/dataiku/app_scripts/dataiku_health/health02/.last_run"
    INTERVAL_SEC=$((60 * 60)) # cada hora

    now_ts=$(date +%s)
    run_services_check=false

    if [ ! -f "$STATE_FILE" ]; then
        # Nunca se ha ejecutado
        run_services_check=true
    else
        last_ts=$(cat "$STATE_FILE" 2>/dev/null || echo 0)
        diff=$((now_ts - last_ts))
        if [ "$diff" -ge "$INTERVAL_SEC" ]; then
        run_services_check=true
        fi
    fi

    if $run_services_check; then
        log_message "INFO" "Ejecutando health02.sh (service status check)"
        /bin/bash /dataiku/app_scripts/dataiku_health/health02/health02.sh
        rc2=$?

        if [ $rc2 -ne 0 ]; then
            log_message "ERROR" "health02.sh falló (exit code $rc2)"
            HEALTH_STATUS=1
        else
            log_message "INFO" "health02.sh terminó correctamente, actualizando timestamp"
            echo "$now_ts" > "$STATE_FILE"
        fi
    else
        log_message "INFO" "Saltando health02.sh (aún no pasan 8 horas desde la última ejecución)"
    fi
else
    log_message "INFO" "health02.sh no ejecutado (deshabilitado en health.sh)"
fi

exit $HEALTH_STATUS




