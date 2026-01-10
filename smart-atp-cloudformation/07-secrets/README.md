# Smart ATP - Secrets Manager Module

This module manages the sensitive configuration for Smart ATP using AWS Secrets Manager. It auto-generates database credentials and stores them securely.

## Components

| File | Description |
|------|-------------|
| `secrets-manager.yaml` | Defines the `ApplicationSecret` resource and its naming structure. |

## Configuration & Standards

### Secret Naming
The secret is created with the standardized name:
`prod/SmartATP/${ClientName}`

*   **Note**: This removes the previous `/app` suffix to simplify the naming structure across the platform.

### Generated Secret Content
The `SecretString` is a JSON object containing:

1.  **DB_PASSWORD**: Auto-generated 32-character secure password.
    *   *Constraints*: Excludes characters `"`, `@`, `/`, `\` to ensure compatibility with connection strings.
2.  **DB_NAME**: Hardcoded to `smartatp`.
3.  **DB_USER**: Dynamically generated as `${ClientName}ProdAdmin`.
    *   *Usage*: This username is retrieved by the RDS module deployment script and passed as the `MasterUsername` to the database stack.

## Usage

### Deployment
This module is usually deployed via the root orchestration or the manual deployment script:

```powershell
pwsh ./deploy-module-07-secrets.ps1 -ClientName "staging"
```

### Retrieval (in Scripts)
To retrieve credentials in PowerShell (e.g., for passing to RDS):

```powershell
$SecretArn = "arn:aws:secretsmanager:..."
$SecretValue = aws secretsmanager get-secret-value --secret-id $SecretArn --query "SecretString" --output text | ConvertFrom-Json
$User = $SecretValue.DB_USER
$Pass = $SecretValue.DB_PASSWORD
```
