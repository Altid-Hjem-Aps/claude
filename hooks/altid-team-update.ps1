# SessionStart hook for Claude Code and Codex on Windows, registered by install.ps1.
# At most once per 24 hours it pulls this clone and, when RULES.md or the skills changed since the last
# install, rewrites the rules block and the skills. Its stdout reaches the starting session as context.
# It must never block or fail a session: any problem is one warning line and exit 0, and the next session
# tries again. It must not start an agent CLI itself, since it already runs inside a starting session.
# altid-team-update.sh does the same on macOS and Linux. Change both together.

# Native commands report through exit codes here. With 'Stop', Windows PowerShell turns their stderr into errors.
$ErrorActionPreference = 'Continue'

# install.ps1 sets this for its own contradiction check session.
if ($env:ALTID_TEAM_SKIP_HOOK) {
    exit 0
}

$Repo = Split-Path -Parent $PSScriptRoot

function Warn([string]$Message) {
    Write-Output "altid-team: the team rules were not updated: $Message"
    exit 0
}

try {
    if (-not (Test-Path -LiteralPath $Repo -PathType Container)) {
        Warn "the clone at $Repo is missing"
    }
    Set-Location -LiteralPath $Repo
    $gitDir = & git rev-parse --absolute-git-dir 2>$null
    if ($LASTEXITCODE -ne 0) {
        Warn "$Repo is not a git clone"
    }
    # The stamp holds the commit whose rules are installed. install.ps1 writes it too.
    $stamp = Join-Path $gitDir 'altid-team-installed'
    if ((Test-Path -LiteralPath $stamp) -and (Get-Item -LiteralPath $stamp).LastWriteTime -gt (Get-Date).AddHours(-24)) {
        exit 0
    }

    $dirty = & git status --porcelain --untracked-files=no 2>$null
    if ($dirty) {
        Warn "the clone at $Repo has local changes"
    }

    # No prompts and a short connect timeout, so an offline machine does not hold up the session.
    $env:GIT_TERMINAL_PROMPT = '0'
    if (-not $env:GIT_SSH_COMMAND) {
        $env:GIT_SSH_COMMAND = 'ssh -o BatchMode=yes -o ConnectTimeout=10'
    }
    & git pull --ff-only --quiet *> $null
    if ($LASTEXITCODE -ne 0) {
        Warn "git pull failed in $Repo (offline, or the branch has diverged)"
    }

    $head = (& git rev-parse HEAD).Trim()
    $installed = ''
    if (Test-Path -LiteralPath $stamp) {
        $installed = [IO.File]::ReadAllText($stamp).Trim()
    }
    if ($installed) {
        & git diff --quiet $installed $head -- RULES.md .claude/skills 2>$null
        if ($LASTEXITCODE -eq 0) {
            [IO.File]::WriteAllText($stamp, "$head`n")
            exit 0
        }
    }

    $errors = [IO.Path]::GetTempFileName()
    $powershell = (Get-Process -Id $PID).Path
    $changed = @(& $powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Repo 'install.ps1') -Sync 2> $errors)
    $code = $LASTEXITCODE
    $lastError = Get-Content -LiteralPath $errors -Tail 1
    Remove-Item -LiteralPath $errors
    if ($code -ne 0) {
        Warn "$lastError"
    }
    [IO.File]::WriteAllText($stamp, "$head`n")
    $files = @($changed | Where-Object { $_ })
    if ($files.Count -gt 0) {
        Write-Output "The Altid team rules were just updated from the team repo. They sit between <!-- altid-team:begin --> and <!-- altid-team:end --> in: $($files -join ', ')."
        Write-Output 'The user asked to be told loudly, in the first reply of this session, about any rule outside that block in those files that contradicts a rule inside it, so those files need that check before anything else.'
    }
} catch {
    Warn $_.Exception.Message
}
