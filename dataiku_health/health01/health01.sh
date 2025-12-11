#!/bin/bash
################
# $Rev::          $: Revision of last commit
# $Author::       $: Author of last commit
# $Date::         $: Date of last commit   Orig: 01-dic-2025
#
# Comments: Validate and configure cgroups in Dataiku DSS.
################
set -x
# Configuración de tareas
ENABLE_TASK1=true  # false para deshabilitar
ENABLE_TASK2=true  # false para deshabilitar

# Función para escribir mensajes al log
     log_message() {
     local level="$1"
     local message="$2"
     local log_file="/dataiku/app_scripts/dataiku_health/health01/health01.log"
     echo "$level: $message at $(date)" >> "$log_file"
        }

# Invocar variables

        if [ -f "$(dirname "$0")/health01.cfg" ]; then
                . "$(dirname "$0")/health01.cfg"
         else
                log_message "ERROR" "Configuration file health01.cfg not found"
           exit 1
        fi

# Obtener el hostname
        HOST_NAME=$(hostname)

# Determinar ENV
        ENVIRONMENT=""
        for env in DEV UAT PERF PROD COB; do
           NODE_LIST="${NODES_ENV[$env]}"
        if echo "$NODE_LIST" | grep -qw "$HOST_NAME"; then
           ENVIRONMENT="$env"
          break
        fi
        done

# Validar entorno
        if [ -z "$ENVIRONMENT" ]; then
         log_message "ERROR" "Could not determine ENVIRONMENT for host $HOST_NAME"
         exit 1
        fi

# Determinar FID
        FID_USER="${FID_USERS[$ENVIRONMENT]}"
         if [ -z "$FID_USER" ]; then
           log_message "ERROR" "FID_USER not defined for ENVIRONMENT=$ENVIRONMENT"
      exit 1
         fi

##### Función para Task 1: Verificar y crear el directorio cgroups de Dataiku DSS ######
        task1() {
     TASK1_SUCCESS=true
     if [ ! -d /sys/fs/cgroup/memory/dataiku ]; then
       mkdir /sys/fs/cgroup/memory/dataiku 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log
       if [ $? -ne 0 ]; then
           log_message "ERROR" "Failed to create /sys/fs/cgroup/memory/dataiku"
           TASK1_SUCCESS=false
       else
           chown -R "${FID_USER}:root" /sys/fs/cgroup/memory/dataiku 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log
           if [ $? -ne 0 ]; then
               log_message "ERROR" "Failed to change ownership of /sys/fs/cgroup/memory/dataiku"
              TASK1_SUCCESS=false
            fi
          fi
        fi
    }

# Función para Task 2: Verificar y actualizar configuraciones
    task2() {
    TASK2_SUCCESS=true
    SSH_UPDATED=false

# Validar o copiar ficheros necesarios sino existen
        SOURCE_DIR="/dataiku/app_scripts/dataiku_health/health01/comps/"
        if [ ! -f "/root/.ssh/id_rsa.pub" ] || [ ! -f "/root/.ssh/id_rsa" ]; then
        if [ -f "$SOURCE_DIR/id_rsa.pub" ] && [ -f "$SOURCE_DIR/id_rsa" ]; then
            mkdir -p /root/.ssh 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log
            if [ $? -ne 0 ]; then
                         log_message "ERROR" "Failed to create /root/.ssh directory"
                         TASK2_SUCCESS=false
                         return
        fi
                        cp "$SOURCE_DIR/id_rsa.pub" "/root/.ssh/id_rsa.pub" 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log
                        cp "$SOURCE_DIR/id_rsa" "/root/.ssh/id_rsa" 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log
                if [ $? -ne 0 ]; then
                         log_message "ERROR" "Failed to copy SSH keys from $SOURCE_DIR"
                         TASK2_SUCCESS=false
             return
        fi
                        chmod 600 "/root/.ssh/id_rsa" 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log
                        chmod 644 "/root/.ssh/id_rsa.pub" 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log
                        chown root:root "/root/.ssh/id_rsa" "/root/.ssh/id_rsa.pub" 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log
                if [ $? -ne 0 ]; then
                         log_message "ERROR" "Failed to set permissions on /root/.ssh/id_rsa and id_rsa.pub"
             TASK2_SUCCESS=false
                         return
        fi
                         log_message "INFO" "SSH keys copied and permissions adjusted from $SOURCE_DIR"
                 else
                         log_message "ERROR" "SSH keys not found in $SOURCE_DIR"
                         TASK2_SUCCESS=false
                          return
                fi
        fi

# Verificar y actualizar authorized_keys2
        if [ ! -d "/etc/ssh/keys/root" ]; then
         mkdir -p /etc/ssh/keys/root 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log
    fi

        if [ ! -f "/etc/ssh/keys/root/authorized_keys2" ]; then
                        touch /etc/ssh/keys/root/authorized_keys2 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log
                        chmod 700 /etc/ssh/keys/root 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log
                        chmod 600 /etc/ssh/keys/root/authorized_keys2 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log
        fi

        if ! grep -qFf "/root/.ssh/id_rsa.pub" "/etc/ssh/keys/root/authorized_keys2" 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log; then
                        cat "/root/.ssh/id_rsa.pub" >> "/etc/ssh/keys/root/authorized_keys2" 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log
                if [ $? -ne 0 ]; then
                 log_message "ERROR" "Failed to update /etc/ssh/keys/root/authorized_keys2"
                 TASK2_SUCCESS=false
                fi
        fi

# Verificar y ajustar PermitRootLogin
        if grep -q '^PermitRootLogin no' /etc/ssh/sshd_config 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log; then
         sed -i 's/^PermitRootLogin no/PermitRootLogin yes/' /etc/ssh/sshd_config 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log
    if [ $? -ne 0 ]; then
         log_message "ERROR" "Failed to update /etc/ssh/sshd_config"
                 TASK2_SUCCESS=false
                else
# Recargar servicio solo si se realizó un cambio
        service sshd reload 2>> /dataiku/app_scripts/dataiku_health/health01/health01.log
        if [ $? -ne 0 ]; then
         log_message "ERROR" "Failed to reload service"
                 TASK2_SUCCESS=false
                else
                SSH_UPDATED=true
                        fi
                fi
        fi
    }

# Ejecutar las tareas si están habilitadas
        if [ "$ENABLE_TASK1" = "true" ]; then
         task1
                else
                 log_message "INFO" "task1 no ejecutado (deshabilitado en el script)"
        fi

        if [ "$ENABLE_TASK2" = "true" ]; then
         task2
                else
                 log_message "INFO" "task2 no ejecutado (deshabilitado en el script)"
        fi

# Verificar si todas las tareas habilitadas fueron exitosas
        SUCCESS=true
        if [ "$ENABLE_TASK1" = "true" ] && ! $TASK1_SUCCESS; then
         SUCCESS=false
        fi
        if [ "$ENABLE_TASK2" = "true" ] && ! $TASK2_SUCCESS; then
         SUCCESS=false
        fi

        if $SUCCESS; then
         log_message "INFO" "Tareas completadas correctamente"
                else

        # Enviar email cada cierto tiempo, independientemente de cada cuanto se ejecute la tarea

        EMAIL_STATE_FILE="/dataiku/app_scripts/dataiku_health/health01/.last_email"
        EMAIL_INTERVAL_SEC=$((1 * 60)) 

                now_ts=$(date +%s)
                send_email=true

        if [ -f "$EMAIL_STATE_FILE" ]; then
         last_ts=$(cat "$EMAIL_STATE_FILE" 2>/dev/null || echo 0)
         diff=$((now_ts - last_ts))
    if [ "$diff" -lt "$EMAIL_INTERVAL_SEC" ]; then
         send_email=false
         log_message "INFO" "Tareas fallaron pero se omite email (último hace ${diff}s). Intervalo: ${EMAIL_INTERVAL_SEC}s"
                fi
        fi
        if $send_email; then
		
 # Validar variable MAILTO (To)
    if [ -z "${MAILTO}" ]; then
        log_message "ERROR" "MAILTO is empty, cannot send email"
        exit 1
    fi

# Validar variable MAILFROM (From)
	if [ -z "${MAILFROM}" ]; then
# Si no viene en el cfg, usar el FID como remitente
	MAILFROM="${FID_USER}@${HOST_NAME}"
    log_message "WARNING" "MAILFROM not set in cfg, using FID_USER: ${MAILFROM}"
	else
	 log_message "INFO" "MAILFROM loaded from cfg: ${MAILFROM}"
	fi				

# Determinar si se incluye CC_LIST en el correo
        CC_HEADER=""
        if [ -n "$CC_LIST" ]; then
         CC_HEADER="Cc: ${CC_LIST}"
        fi

# Enviar notificación por correo si alguna tarea falla
         log_message "INFO" "Intentando enviar email con sendmail"
         LOGO_PATH="/dataiku/app_scripts/dataiku_health/health01/comps/logo.png"
        if [ ! -f "$LOGO_PATH" ]; then
         log_message "ERROR" "Logo file not found at $LOGO_PATH"
                LOGO_CID=""
                else
                LOGO_CID="logo.cid"
        fi

# Crear correo
BOUNDARY="boundary_$(date +%s)"
cat <<EOF | /usr/sbin/sendmail -t -v >> /dataiku/app_scripts/dataiku_health/health01/mailx_output.log 2>> /dataiku/app_scripts/dataiku_health/health01/mailx_error.log
To: ${MAILTO}
${CC_HEADER}
From: ${MAILFROM}
Subject: ${SUBJECT} ${HOST_NAME}
MIME-Version: 1.0
Content-Type: multipart/related; boundary="${BOUNDARY}"

--${BOUNDARY}
Content-Type: text/html; charset=us-ascii

<html>
<body>
<p>Hello Team,</p>
<h4 style="color: #ff1b44 !important; font-weight: bold;">Error completing tasks on node ${ENVIRONMENT}: ${HOST_NAME}</h4>
<p>&bull; check logs in: /dataiku/app_scripts/dataiku_health/health01/health01.log</p>
<p>Get to work!</p>
<p>Greetings.</p>
<p style="color: #003746 !important; font-weight: bold; margin-top: 30px; margin-bottom: 5px;">Data Analytics | Cognitive Services & MLOps</p>
$(if [ -n "$LOGO_CID" ]; then
echo "<img src='cid:${LOGO_CID}' alt='Banamex Logo' style='width:150px; height:40px; display: block; margin-top: 0px; margin-right: 0px; margin-bottom: 0px; margin-left: 15px;'>"
fi)
</body>
</html>

$(if [ -n "$LOGO_CID" ]; then
        echo "--${BOUNDARY}"
        echo "Content-Type: image/png"
        echo "Content-Transfer-Encoding: base64"
        echo "Content-ID: <${LOGO_CID}>"
        echo ""
        base64 "$LOGO_PATH"
        echo "--${BOUNDARY}--"
fi)
EOF

       status=$?
        if [ $status -ne 0 ]; then
            log_message "ERROR" "Could not send failure email! Check mailx_error.log for details"
        else
            log_message "INFO" "Email sent successfully"
                        echo "$now_ts" > "$EMAIL_STATE_FILE"
        fi
    fi
fi
exit 0
