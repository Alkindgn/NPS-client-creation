# Synchronisation NPS Windows ↔ Zabbix

Deux scripts PowerShell qui automatisent la configuration d'un serveur
Windows **NPS (Network Policy Server)** comme serveur RADIUS pour un parc de
switchs, à partir d'un inventaire dynamique récupéré depuis **Zabbix**.

Ce repo est complémentaire du projet [radius-deploy] qui pousse la
configuration RADIUS côté switchs Cisco (via Netmiko) — ici on configure le
pendant côté serveur NPS.

## Scripts

### `Get-ZabbixInventory.ps1`

Interroge l'API Zabbix (`host.get`) pour récupérer tous les hôtes dont le nom
contient "Switch" ou "SW", détecte le constructeur (Cisco → `ios`,
Fortinet → `fortios`, sinon `unknown`), et exporte le résultat dans
`inventory.json`.

### `Sync-NpsFromZabbix.ps1`

Lit `inventory.json` et, pour chaque switch, crée ou met à jour le client
RADIUS correspondant sur le serveur NPS (`New-NpsRadiusClient` /
`Set-NpsRadiusClient`), en réutilisant la clé partagée définie dans un
template NPS existant (`Get-NpsSharedSecretTemplate`) — la clé n'est donc
jamais stockée dans un fichier.

## Prérequis

- Windows Server avec le rôle NPS installé et le module PowerShell NPS
  disponible (`Get-NpsRadiusClient`, `New-NpsRadiusClient`, etc.)
- Un template de secret partagé NPS déjà créé (ex: `SharedSecret_SWITCHS_Agences`)
- Un token API Zabbix avec les droits de lecture sur les hôtes

## Configuration (variables d'environnement)

Aucune valeur sensible ou spécifique à l'environnement n'est en dur dans le
code. Copier le modèle et l'adapter :

```powershell
Copy-Item .env.example .env
notepad .env
```

| Variable            | Description                                      | Défaut                            |
|---------------------|---------------------------------------------------|------------------------------------|
| `ZABBIX_URL`        | URL de l'API JSON-RPC Zabbix                       | *(obligatoire)*                    |
| `ZABBIX_API_TOKEN`  | Token API Zabbix (secret)                          | *(obligatoire)*                    |
| `WORKING_DIR`        | Dossier de travail (contient `inventory.json`)    | `C:\script_alkin`                  |
| `NPS_TEMPLATE_NAME`  | Nom du template de secret partagé NPS             | `SharedSecret_SWITCHS_Agences`     |

Charger le `.env` avant exécution (PowerShell ne le fait pas nativement) :

```powershell
Get-Content .env | ForEach-Object {
    if ($_ -match '^\s*([^#=]+)=(.*)$') {
        [System.Environment]::SetEnvironmentVariable($matches[1].Trim(), $matches[2].Trim())
    }
}
```

Ou définir les variables directement dans la session :

```powershell
$env:ZABBIX_URL = "https://votre-zabbix/zabbix/api_jsonrpc.php"
$env:ZABBIX_API_TOKEN = "votre_token"
```

## Utilisation

```powershell
.\Get-ZabbixInventory.ps1
.\Sync-NpsFromZabbix.ps1
```

## Sécurité

- Ne jamais committer `.env` ni `inventory.json` réel (déjà exclus via `.gitignore`).
- Le bypass de validation de certificat SSL est conservé dans
  `Get-ZabbixInventory.ps1` (utile en cas de certificat interne auto-signé
  sur Zabbix). Il désactive la vérification TLS pour tout le process
  PowerShell le temps de l'exécution — à garder en tête si le script est
  réutilisé ailleurs.
- Si un token API a été exposé (partagé, commité par erreur, etc.), révoquez-le
  et régénérez-en un nouveau immédiatement côté Zabbix.
