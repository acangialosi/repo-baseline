<#
.SYNOPSIS
  First-run GitHub settings for a new repository. Public and private repositories get different settings.
.DESCRIPTION
  Needs the GitHub CLI signed in as the repository owner. Safe to run again.
  Run with -WhatIf first: it reads current settings and prints what would change.
.PARAMETER Create
  Create the repository from the repo-baseline template first, private unless -Public is given.
  Does nothing extra if the repository already exists.
.PARAMETER Template
  The template that -Create copies. Defaults to repo-baseline in your own account.
.PARAMETER Checks
  Names of the GitHub Actions jobs that must pass before a merge. When omitted, existing required
  checks are kept; a repository with none gets 'security' and 'test' if it has those workflows.
.PARAMETER RequireCodeOwnerReview
  Require code-owner review. Use only once agents open pull requests under an identity other than
  yours: you cannot approve your own pull request.
.EXAMPLE
  .\New-RepoBaseline.ps1 -Repo my-app -Create
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$Repo,
    [string]$Owner,
    [string[]]$Checks,
    [switch]$Create,
    [switch]$Public,
    [string]$Template,
    [switch]$RequireCodeOwnerReview
)

# Native commands are checked through $LASTEXITCODE, which also works in Windows PowerShell 5.1.
$ErrorActionPreference = 'Continue'
$failures = New-Object System.Collections.Generic.List[string]

function Invoke-Gh {
    param([string[]]$Arguments)
    $output = & gh api @Arguments
    if ($LASTEXITCODE -ne 0) { throw "gh api $($Arguments -join ' ') failed: $($output -join ' ')" }
    ($output -join "`n")
}

function Send-Json {
    param([string]$Method, [string]$Path, $Body)
    $file = [IO.Path]::GetTempFileName()
    try {
        # WriteAllText writes UTF-8 without a byte order mark, which the API requires.
        [IO.File]::WriteAllText($file, (ConvertTo-Json -InputObject $Body -Depth 20))
        Invoke-Gh @('-X', $Method, $Path, '--input', $file) | Out-Null
    } finally { Remove-Item -LiteralPath $file -WhatIf:$false }
}

function Invoke-Step {
    param([string]$Name, [string]$Description, [scriptblock]$Action)
    if (-not $PSCmdlet.ShouldProcess($Repo, $Description)) { return }
    try { & $Action }
    catch {
        $failures.Add("${Name}: $($_.Exception.Message)")
        Write-Warning $failures[$failures.Count - 1]
    }
}

function Set-Ruleset {
    param([string]$Name, [object[]]$Rules, $Existing)
    $body = @{
        name = $Name; target = 'branch'; enforcement = 'active'
        conditions = @{ ref_name = @{ include = @('~DEFAULT_BRANCH'); exclude = @() } }
        rules = @($Rules)
    }
    if ($Existing) {
        $body.bypass_actors = @($Existing.bypass_actors | Where-Object { $_ })
        Send-Json 'PUT' "$base/rulesets/$($Existing.id)" $body
    } else {
        Send-Json 'POST' "$base/rulesets" $body
    }
}

if (-not $Owner) { $Owner = & gh api user --jq .login }
$base = "repos/$Owner/$Repo"

if ($Create) {
    $null = & gh api $base 2>$null
    if ($LASTEXITCODE -ne 0) {
        $visibility = if ($Public) { 'public' } else { 'private' }
        if (-not $PSCmdlet.ShouldProcess("$Owner/$Repo", "Create a $visibility repository from repo-baseline")) {
            Write-Host 'The settings can be previewed once the repository exists.'
            exit 0
        }
        if (-not $Template) { $Template = "$(& gh api user --jq .login)/repo-baseline" }
        & gh repo create "$Owner/$Repo" --template $Template "--$visibility"
        if ($LASTEXITCODE -ne 0) { Write-Error "Could not create $Owner/$Repo."; exit 1 }
        # The template's files are copied after the repository appears.
        $copied = $false
        foreach ($attempt in 1..30) {
            $null = & gh api "$base/contents/.github/workflows/copilot-review.yml" 2>$null
            if ($LASTEXITCODE -eq 0) { $copied = $true; break }
            Start-Sleep -Seconds 2
        }
        if (-not $copied) {
            Write-Error "Created $Owner/$Repo, but the template files have not arrived. Run the script again shortly."
            exit 1
        }
    }
}

try {
    $info = Invoke-Gh @($base) | ConvertFrom-Json
    $rulesets = @{}
    foreach ($item in (Invoke-Gh @("$base/rulesets?per_page=100") | ConvertFrom-Json)) {
        if ($item) { $rulesets[$item.name] = Invoke-Gh @("$base/rulesets/$($item.id)") | ConvertFrom-Json }
    }
} catch {
    Write-Error "Could not read $Owner/${Repo}: $($_.Exception.Message)"
    exit 1
}
$isPublic = $info.visibility -eq 'public'
Write-Host "$Owner/$Repo is $($info.visibility)."

# --- Every repository -------------------------------------------------------

Invoke-Step 'merge settings' 'Squash merge only; delete branches after merge' {
    Invoke-Gh @('-X', 'PATCH', $base, '-F', 'allow_squash_merge=true', '-F', 'allow_merge_commit=false',
        '-F', 'allow_rebase_merge=false', '-F', 'delete_branch_on_merge=true') | Out-Null
}

Invoke-Step 'Dependabot' 'Enable Dependabot alerts and security updates' {
    Invoke-Gh @('-X', 'PUT', "$base/vulnerability-alerts") | Out-Null
    Invoke-Gh @('-X', 'PUT', "$base/automated-security-fixes") | Out-Null
}

# --- Main branch ------------------------------------------------------------

$main = $rulesets['Main branch protection']
$required = @($Checks | Where-Object { $_ } | ForEach-Object { @{ context = $_; integration_id = 15368 } })
if (-not $required -and $main) {
    $required = @($main.rules | Where-Object { $_.type -eq 'required_status_checks' } |
        ForEach-Object { $_.parameters.required_status_checks })
}
if (-not $required) {
    foreach ($name in 'security', 'test') {
        $null = & gh api "$base/contents/.github/workflows/$name.yml" 2>$null
        if ($LASTEXITCODE -eq 0) { $required += @{ context = $name; integration_id = 15368 } }
    }
}
# Require the Copilot review check only once its workflow is on the default branch;
# requiring a check that no workflow reports would block every pull request.
$null = & gh api "$base/contents/.github/workflows/copilot-review.yml" 2>$null
if ($LASTEXITCODE -eq 0) {
    if (@($required | ForEach-Object { $_.context }) -notcontains 'copilot-review') {
        $required += @{ context = 'copilot-review'; integration_id = 15368 }
    }
} else {
    Write-Warning 'No copilot-review.yml on the default branch, so a Copilot review is not required to merge.'
}
$codeOwner = [bool]$RequireCodeOwnerReview
if (-not $codeOwner -and $main) {
    # Never switch code-owner review off just because the flag was left out.
    $codeOwner = [bool]($main.rules | Where-Object { $_.type -eq 'pull_request' }).parameters.require_code_owner_review
}
$rules = @(
    @{ type = 'deletion' }
    @{ type = 'non_fast_forward' }
    @{ type = 'pull_request'; parameters = @{
            allowed_merge_methods = @('squash'); required_approving_review_count = 0
            dismiss_stale_reviews_on_push = $false; require_code_owner_review = $codeOwner
            require_last_push_approval = $false; required_review_thread_resolution = $true } }
)
if ($required) {
    $rules += @{ type = 'required_status_checks'; parameters = @{
            strict_required_status_checks_policy = $true; required_status_checks = @($required) } }
} else {
    Write-Warning 'No required checks yet. Run again with -Checks once the build and test jobs exist.'
}
Invoke-Step 'main ruleset' 'Create or update "Main branch protection"' {
    Set-Ruleset 'Main branch protection' $rules $main
}

Invoke-Step 'Copilot ruleset' 'Create or update "Automatic Copilot code review"' {
    Set-Ruleset 'Automatic Copilot code review' @(@{ type = 'copilot_code_review'; parameters = @{
                review_draft_pull_requests = $false; review_on_push = $true } }) $rulesets['Automatic Copilot code review']
}

# --- By visibility ----------------------------------------------------------

if ($isPublic) {
    Invoke-Step 'secret scanning' 'Enable secret scanning and push protection' {
        Send-Json 'PATCH' $base @{ security_and_analysis = @{
                secret_scanning = @{ status = 'enabled' }
                secret_scanning_push_protection = @{ status = 'enabled' } } }
    }
    Invoke-Step 'vulnerability reporting' 'Enable private vulnerability reporting' {
        Invoke-Gh @('-X', 'PUT', "$base/private-vulnerability-reporting") | Out-Null
    }
    # Fails on a repository with nothing to analyse yet; run the script again after adding code.
    Invoke-Step 'CodeQL' 'Enable CodeQL default setup' {
        Invoke-Gh @('-X', 'PATCH', "$base/code-scanning/default-setup", '-f', 'state=configured') | Out-Null
    }
} else {
    Write-Host ('Skipped for a non-public repository: secret scanning, push protection, private vulnerability ' +
        'reporting and CodeQL. The secret-scan workflow from the template covers secrets instead.')
}

if ($failures.Count) {
    Write-Host "`n$($failures.Count) step(s) failed:"
    $failures | ForEach-Object { Write-Host "  $_" }
    exit 1
}
Write-Host "`nDone."
