# --- CONFIGURATION ---
# Aucune valeur sensible en dur : tout vient de variables d'environnement.
# Utilisez un fichier .env chargé en amont, des variables machine, ou un
# gestionnaire de secrets (ex: Windows Credential Manager, Vault...).

$ZabbixUrl  = $env:ZABBIX_URL
$ApiToken   = $env:ZABBIX_API_TOKEN
$WorkingDir = if ($env:WORKING_DIR) { $env:WORKING_DIR } else { "C:\script_alkin" }
$JsonPath   = "$WorkingDir\inventory.json"

if (-not $ZabbixUrl -or -not $ApiToken) {
    Write-Error "Variables d'environnement manquantes : ZABBIX_URL et/ou ZABBIX_API_TOKEN."
    Write-Host "Exemple : `$env:ZABBIX_URL='https://votre-zabbix/zabbix/api_jsonrpc.php'"
    Write-Host "          `$env:ZABBIX_API_TOKEN='votre_token'"
    exit 1
}

# TLS 1.2
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# Bypass de la validation du certificat SSL (nécessaire ici, ex: certificat
# interne auto-signé sur le serveur Zabbix). Restez conscient que ça
# désactive la vérification pour tout le process PowerShell tant qu'il tourne.
[Net.ServicePointManager]::ServerCertificateValidationCallback = {$true}

# Header Authorization (Méthode Bearer pour Zabbix 6.4+)
$Headers = @{
    "Authorization" = "Bearer $ApiToken"
    "Content-Type"  = "application/json"
}

# Payload sans le champ "auth" (interdit dans les versions récentes)
$Payload = @{
    jsonrpc = "2.0"
    method  = "host.get"
    params  = @{
        output = @("hostid", "name")
        selectInterfaces = @("ip")
        filter = @{ status = "0" }
    }
    id      = 1
} | ConvertTo-Json -Depth 10

try {
    Write-Host "Collecte des données Zabbix..." -ForegroundColor Cyan
    $Response = Invoke-RestMethod -Uri $ZabbixUrl -Method Post -Body $Payload -Headers $Headers

    if ($null -eq $Response.result -or $Response.result.Count -eq 0) {
        Write-Warning "Aucun hôte récupéré. Vérifiez les droits du Token."
        exit
    }

    $Inventory = New-Object System.Collections.Generic.List[PSCustomObject]

    foreach ($hostObj in $Response.result) {
        $name = $hostObj.name
        $nameUpper = $name.ToUpper()

        # --- LOGIQUE DE FILTRAGE MULTI-CONSTRUCTEUR ---
        $isSwitch = $name -match "Switch" -or $name -match "SW"

        if ($isSwitch) {
            $ip = $hostObj.interfaces[0].ip
            if (-not $ip) { continue }

            # Détection précise du modèle
            if ($nameUpper.Contains("CISCO")) {
                $model = "ios"
            }
            elseif ($nameUpper.Contains("FORTINET")) {
                $model = "fortios"
            }
            else {
                $model = "unknown"
            }

            $Inventory.Add([PSCustomObject]@{
                name      = $name
                ip        = $ip
                model     = $model
                zabbix_id = $hostObj.hostid
            })
        }
    }

    # --- EXPORT FINAL ---
    if ($Inventory.Count -gt 0) {
        $Inventory | ConvertTo-Json -Depth 10 | Out-File -FilePath $JsonPath -Encoding utf8

        # Résumé console pour debug
        $ciscoCount = ($Inventory | Where-Object { $_.model -eq "ios" }).Count
        $fortiCount = ($Inventory | Where-Object { $_.model -eq "fortios" }).Count

        Write-Host "Export terminé avec succès :" -ForegroundColor Green
        Write-Host " - Cisco (ios)    : $ciscoCount"
        Write-Host " - Fortinet (fortios) : $fortiCount"
        Write-Host " - Inconnu (unknown)  : $($Inventory.Count - $ciscoCount - $fortiCount)"
    } else {
        Write-Warning "Filtrage terminé : aucun appareil correspondant trouvé."
    }
}
catch {
    Write-Host "ERREUR : $($_.Exception.Message)" -ForegroundColor Red
}
