# --- CONFIGURATION ---
# Chemin de l'inventaire et nom du template NPS externalisés (pas de secret
# ici : la clé partagée est récupérée dynamiquement depuis le template NPS,
# jamais stockée en dur dans ce script).

$JsonPath     = if ($env:WORKING_DIR) { "$env:WORKING_DIR\inventory.json" } else { "C:\script_alkin\inventory.json" }
$TemplateName = if ($env:NPS_TEMPLATE_NAME) { $env:NPS_TEMPLATE_NAME } else { "SharedSecret_SWITCHS_Agences" }

# 1. Vérification de l'existence du fichier d'inventaire
if (-not (Test-Path $JsonPath)) {
    Write-Error "Fichier $JsonPath introuvable."
    exit
}

# 2. Récupération du Secret depuis le Template (Méthode de secours pour Windows 2019)
$Template = Get-NpsSharedSecretTemplate | Where-Object { $_.Name -eq $TemplateName }
if (-not $Template) {
    Write-Error "Le template NPS nommé '$TemplateName' n'existe pas."
    exit
}
$SecretPartage = $Template.SharedSecret

# --- CHARGEMENT ---
$Inventory = Get-Content $JsonPath | ConvertFrom-Json

Write-Host "Initialisation du serveur NPS (Version compatible)..." -ForegroundColor Cyan

foreach ($sw in $Inventory) {
    $name = $sw.name
    $ip   = $sw.ip

    try {
        # Vérifier si le client existe déjà
        $existing = Get-NpsRadiusClient | Where-Object { $_.Name -eq $name }

        if ($null -eq $existing) {
            # Création avec le secret récupéré du template
            New-NpsRadiusClient -Name $name `
                                -Address $ip `
                                -SharedSecret $SecretPartage `
                                -VendorName "RADIUS Standard" `
                                -ErrorAction Stop
            Write-Host "  [+] Ajouté : $name" -ForegroundColor Green
        }
        else {
            # Mise à jour si déjà présent
            Set-NpsRadiusClient -Name $name `
                                -Address $ip `
                                -SharedSecret $SecretPartage `
                                -VendorName "RADIUS Standard"
            Write-Host "  [~] Mis à jour : $name" -ForegroundColor Yellow
        }
    }
    catch {
        Write-Host "  [-] Erreur sur $name : $($_.Exception.Message)" -ForegroundColor Red
    }
}

Write-Host "`nSynchronisation terminée." -ForegroundColor Cyan
