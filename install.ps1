# Installs the Altid team rules and skills (Windows).
#
#   install.ps1             write the rules block, copy the skills, register the update hook, check for contradictions
#   install.ps1 -Check      run the contradiction check again
#   install.ps1 -Uninstall  remove the rules block and the update hook
#   install.ps1 -Sync       write the rules block and the skills only, and print each instruction file whose block
#                           changed (used by hooks/altid-team-update.ps1)
#
# The rules go between the markers below in ~/.claude/CLAUDE.md, and in AGENTS.md in the Codex home when it exists.
# Everything outside the markers is left byte-for-byte as it was.
# install.sh does the same on macOS and Linux. Change both together.
[CmdletBinding()]
param([switch]$Check, [switch]$Uninstall, [switch]$Sync)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2

$Repo = $PSScriptRoot
$Begin = '<!-- altid-team:begin -->'
$End = '<!-- altid-team:end -->'
$ClaudeDir = Join-Path $HOME '.claude'
$CodexDir = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' }
$HookId = 'altid-team-update'
# The hook runs with the same PowerShell that ran the install. Forward slashes work in every shell a hook may use.
$PowerShellExe = (Get-Process -Id $PID).Path -replace '\\', '/'
$HookScript = (Join-Path $Repo "hooks/$HookId.ps1") -replace '\\', '/'
$HookCmd = "`"$PowerShellExe`" -NoProfile -ExecutionPolicy Bypass -File `"$HookScript`""
$Utf8 = New-Object System.Text.UTF8Encoding($false)

function Fail([string]$Message) {
    [Console]::Error.WriteLine("altid-team: $Message")
    exit 1
}

function Say([string]$Message) {
    Write-Host "altid-team: $Message"
}

# Reads a file as its byte order mark (kept as is) and its UTF-8 text. A missing file is empty.
function Read-Doc([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return @{ Bom = [byte[]]@(); Text = '' }
    }
    $bytes = [IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        return @{ Bom = [byte[]](0xEF, 0xBB, 0xBF); Text = $Utf8.GetString($bytes, 3, $bytes.Length - 3) }
    }
    return @{ Bom = [byte[]]@(); Text = $Utf8.GetString($bytes) }
}

# Writes the file only when its bytes change. Returns $true when it changed.
function Write-Doc([string]$Path, [byte[]]$Bom, [string]$Text) {
    $new = [byte[]]($Bom + $Utf8.GetBytes($Text))
    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        $old = [IO.File]::ReadAllBytes($Path)
        if ([Convert]::ToBase64String($old) -eq [Convert]::ToBase64String($new)) {
            return $false
        }
    }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
    [IO.File]::WriteAllBytes($Path, $new)
    return $true
}

# Splits text around its block. $null when there is no block. A file has either no markers, or exactly one
# begin marker followed by one end marker.
function Split-Block([string]$Text, [string]$File) {
    if ($Text -eq '') {
        return $null
    }
    $b = $Text.Split([string[]]@($Begin), [StringSplitOptions]::None)
    $e = $Text.Split([string[]]@($End), [StringSplitOptions]::None)
    if ($b.Count -eq 1 -and $e.Count -eq 1) {
        return $null
    }
    if ($b.Count -eq 2 -and $e.Count -eq 2) {
        $in = $b[1].Split([string[]]@($End), [StringSplitOptions]::None)
        if ($in.Count -eq 2) {
            return @{ Pre = $b[0]; Post = $in[1] }
        }
    }
    Fail "$File has a malformed altid-team block. It needs exactly one $Begin followed by one $End. Fix it by hand and run again."
}

# The file's new content with RULES.md in its block. Fails on a malformed block.
function Render-Block([string]$File) {
    $rules = (Read-Doc (Join-Path $Repo 'RULES.md')).Text
    if (-not $rules.EndsWith("`n")) {
        $rules += "`n"
    }
    $block = "$Begin`n$rules$End"
    $doc = Read-Doc $File
    $text = $doc.Text
    $parts = Split-Block $text $File
    if ($null -ne $parts) {
        $new = $parts.Pre + $block + $parts.Post
    } elseif ($text -eq '') {
        $new = "$block`n"
    } elseif ($text.EndsWith("`n")) {
        $new = "$text`n$block`n"
    } else {
        $new = "$text`n`n$block`n"
    }
    return @{ Bom = $doc.Bom; Text = $new }
}

# Removes the block from the file, with the newlines Render-Block added around it.
function Remove-Block([string]$File) {
    if (-not (Test-Path -LiteralPath $File -PathType Leaf)) {
        return
    }
    $doc = Read-Doc $File
    $parts = Split-Block $doc.Text $File
    if ($null -eq $parts) {
        return
    }
    $post = $parts.Post
    if ($post.StartsWith("`n")) {
        $post = $post.Substring(1)
    }
    $pre = $parts.Pre
    if ($post -eq '' -and $pre.EndsWith("`n`n")) {
        $pre = $pre.Substring(0, $pre.Length - 1)
    }
    if (Write-Doc $File $doc.Bom ($pre + $post)) {
        Say "removed the rules block from $File"
    }
}

function Copy-Skills {
    New-Item -ItemType Directory -Force -Path (Join-Path $ClaudeDir 'skills') | Out-Null
    Copy-Item (Join-Path $Repo '.claude/skills/*') (Join-Path $ClaudeDir 'skills') -Recurse -Force
}

function Get-Prop($Object, [string]$Name) {
    if ($null -eq $Object) {
        return $null
    }
    $prop = $Object.PSObject.Properties[$Name]
    if ($null -eq $prop) {
        return $null
    }
    return , $prop.Value
}

# A JSON array property as an array, empty when missing.
function Get-Array($Object, [string]$Name) {
    $value = Get-Prop $Object $Name
    if ($null -eq $value) {
        return , @()
    }
    return , @($value)
}

function Read-Json([string]$File) {
    $text = (Read-Doc $File).Text
    try {
        $object = $text | ConvertFrom-Json
    } catch {
        Fail "$File is not valid JSON. Fix it by hand and run again."
    }
    if ($object -isnot [System.Management.Automation.PSCustomObject]) {
        Fail "$File is not a JSON object. Fix it by hand and run again."
    }
    return $object
}

function Write-Json([string]$File, $Object) {
    $json = ($Object | ConvertTo-Json -Depth 100) + "`n"
    return (Write-Doc $File ([byte[]]@()) $json)
}

function Test-Ours($Handler) {
    $command = Get-Prop $Handler 'command'
    return ($command -is [string] -and $command.Contains($HookId))
}

# Drops our hook from every SessionStart group, and drops a group it leaves empty.
function Remove-OurHooks($Groups) {
    $out = New-Object System.Collections.ArrayList
    foreach ($group in $Groups) {
        $handlers = Get-Array $group 'hooks'
        $mine = @($handlers | Where-Object { Test-Ours $_ })
        if ($mine.Count -eq 0) {
            [void]$out.Add($group)
            continue
        }
        $rest = @($handlers | Where-Object { -not (Test-Ours $_) })
        if ($rest.Count -gt 0) {
            $group.hooks = $rest
            [void]$out.Add($group)
        }
    }
    return , $out.ToArray()
}

# Registers the update hook as a SessionStart hook in the hooks file (Claude settings.json or Codex hooks.json,
# same shape). Other settings and hooks stay. An entry from an older clone path is replaced.
# Returns $true when the file changed.
function Register-Hook([string]$File) {
    if (Test-Path -LiteralPath $File -PathType Leaf) {
        $settings = Read-Json $File
    } else {
        $settings = [pscustomobject]@{}
    }
    $hooks = Get-Prop $settings 'hooks'
    if ($null -eq $hooks) {
        $hooks = [pscustomobject]@{}
        $settings | Add-Member -NotePropertyName hooks -NotePropertyValue $hooks
    }
    $groups = Get-Array $hooks 'SessionStart'
    foreach ($group in $groups) {
        foreach ($handler in (Get-Array $group 'hooks')) {
            if ((Get-Prop $handler 'command') -eq $HookCmd) {
                return $false
            }
        }
    }
    $kept = Remove-OurHooks $groups
    $ours = [pscustomobject]@{
        matcher = 'startup'
        hooks = @([pscustomobject]@{ type = 'command'; command = $HookCmd; timeout = 30 })
    }
    $hooks | Add-Member -Force -NotePropertyName SessionStart -NotePropertyValue (@($kept) + $ours)
    return (Write-Json $File $settings)
}

function Unregister-Hook([string]$File) {
    if (-not (Test-Path -LiteralPath $File -PathType Leaf)) {
        return
    }
    $settings = Read-Json $File
    $hooks = Get-Prop $settings 'hooks'
    $groups = Get-Array $hooks 'SessionStart'
    $found = $false
    foreach ($group in $groups) {
        foreach ($handler in (Get-Array $group 'hooks')) {
            if (Test-Ours $handler) {
                $found = $true
            }
        }
    }
    if (-not $found) {
        return
    }
    $kept = Remove-OurHooks $groups
    if ($kept.Count -eq 0) {
        $hooks.PSObject.Properties.Remove('SessionStart')
    } else {
        $hooks.SessionStart = $kept
    }
    if (@($hooks.PSObject.Properties).Count -eq 0) {
        $settings.PSObject.Properties.Remove('hooks')
    }
    if (Write-Json $File $settings) {
        Say "removed the update hook from $File"
    }
}

# Asks an agent CLI for rules outside the block in the file that contradict it, and returns its answer.
# It runs in an empty folder so no project instructions mix in. ALTID_TEAM_SKIP_HOOK keeps our own
# SessionStart hook from running inside that session.
function Invoke-ContradictionCheck([string]$File) {
    $content = (Read-Doc $File).Text
    $prompt = "Below is the global instruction file of an AI coding agent. The part between the lines $Begin and $End holds the Altid team rules.`n" +
        "List every rule outside that part that contradicts a rule inside it. A rule that is only stricter, or only adds detail, is not a contradiction.`n" +
        "For each contradiction write one line: the outside rule in quotes, then the team rule it contradicts. Write only those lines.`n" +
        "If there are none, answer with exactly NO_CONTRADICTIONS and nothing else.`n`n" +
        "--- FILE START ---`n$($content.TrimEnd("`n"))`n--- FILE END ---"
    $dir = Join-Path ([IO.Path]::GetTempPath()) ("altid-team-" + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $dir | Out-Null
    # UTF-8 both ways, so Danish letters reach the CLI and come back intact.
    $OutputEncoding = $Utf8
    [Console]::OutputEncoding = $Utf8
    $env:ALTID_TEAM_SKIP_HOOK = '1'
    Push-Location -LiteralPath $dir
    try {
        if (Get-Command claude -ErrorAction SilentlyContinue) {
            $answer = $prompt | & claude -p --tools=
        } else {
            $answer = $prompt | & codex exec --skip-git-repo-check -
        }
        $code = $LASTEXITCODE
    } finally {
        Pop-Location
        Remove-Item Env:ALTID_TEAM_SKIP_HOOK
        Remove-Item -Recurse -Force -LiteralPath $dir
    }
    if ($code -ne 0) {
        Fail "the contradiction check failed for $File. Run install.ps1 -Check to try again."
    }
    return ($answer | Out-String).Trim()
}

# Checks each file given. Returns $true when any of them has contradictions.
function Test-Contradictions([string[]]$Files) {
    $found = $false
    foreach ($file in $Files) {
        Say "checking $file for rules that contradict the team rules"
        $answer = Invoke-ContradictionCheck $file
        if ($answer -eq 'NO_CONTRADICTIONS') {
            Say "no contradicting rules in $file"
            continue
        }
        $found = $true
        $line = '#' * 80
        Write-Host ''
        Write-Host $line
        Write-Host '#  ALTID TEAM RULES: CONTRADICTIONS FOUND'
        Write-Host "#  in $file"
        Write-Host $line
        Write-Host $answer
        Write-Host $line
        Write-Host '#  Nothing outside the altid-team block was changed. Resolve these by hand.'
        Write-Host $line
        Write-Host ''
    }
    return $found
}

# The instruction files to write: always Claude's, and Codex's when Codex is installed.
function Get-Targets {
    $targets = @(Join-Path $ClaudeDir 'CLAUDE.md')
    if (Test-Path -LiteralPath $CodexDir -PathType Container) {
        $targets += Join-Path $CodexDir 'AGENTS.md'
    }
    return , $targets
}

# Renders every target first and only then writes, so a malformed block or hooks file stops the install
# before anything is changed. Returns the files whose block changed.
function Write-Blocks([switch]$Report) {
    $targets = Get-Targets
    $rendered = New-Object System.Collections.ArrayList
    foreach ($file in $targets) {
        [void]$rendered.Add((Render-Block $file))
    }
    foreach ($file in @((Join-Path $ClaudeDir 'settings.json'), (Join-Path $CodexDir 'hooks.json'))) {
        if (Test-Path -LiteralPath $file -PathType Leaf) {
            Read-Json $file | Out-Null
        }
    }
    $changed = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $targets.Count; $i++) {
        if (Write-Doc $targets[$i] $rendered[$i].Bom $rendered[$i].Text) {
            [void]$changed.Add($targets[$i])
            if ($Report) { Say "wrote the team rules into $($targets[$i])" }
        } elseif ($Report) {
            Say "the team rules in $($targets[$i]) are already current"
        }
    }
    return , $changed.ToArray()
}

# The file holding the commit whose rules are installed. Inside the clone's git folder, so it never makes it dirty.
function Get-StampPath {
    $gitDir = & git -C $Repo rev-parse --absolute-git-dir
    if ($LASTEXITCODE -ne 0) {
        Fail "$Repo is not a git clone, so it cannot update itself. Clone the repo and run install.ps1 from the clone."
    }
    return Join-Path $gitDir 'altid-team-installed'
}

function Assert-AgentCli {
    if (-not (Get-Command claude -ErrorAction SilentlyContinue) -and -not (Get-Command codex -ErrorAction SilentlyContinue)) {
        Fail 'neither claude nor codex is on PATH, and the contradiction check needs one of them. Install Claude Code or Codex and run again.'
    }
}

function Install-TeamRules {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Fail 'git is required: the update hook pulls this clone with git'
    }
    $stamp = Get-StampPath
    Assert-AgentCli

    $changed = Write-Blocks -Report
    Copy-Skills
    Say "copied the skills to $(Join-Path $ClaudeDir 'skills')"
    # The update hook reads this to know which commit's rules are installed.
    $head = & git -C $Repo rev-parse HEAD
    [IO.File]::WriteAllText($stamp, "$head`n")

    $settings = Join-Path $ClaudeDir 'settings.json'
    if (Register-Hook $settings) {
        Say "registered the update hook in $settings"
    }
    if (Test-Path -LiteralPath $CodexDir -PathType Container) {
        $codexHooks = Join-Path $CodexDir 'hooks.json'
        if (Register-Hook $codexHooks) {
            Say "registered the update hook in $codexHooks. Run /hooks in Codex once to trust it."
        }
        $override = Join-Path $CodexDir 'AGENTS.override.md'
        if ((Test-Path -LiteralPath $override -PathType Leaf) -and (Get-Item -LiteralPath $override).Length -gt 0) {
            Say "warning: $override exists, so Codex ignores AGENTS.md and the team rules in it"
        }
    }

    if ($changed.Count -gt 0 -and (Test-Contradictions $changed)) {
        exit 1
    }
}

if ($Uninstall) {
    Remove-Block (Join-Path $ClaudeDir 'CLAUDE.md')
    Remove-Block (Join-Path $CodexDir 'AGENTS.md')
    Unregister-Hook (Join-Path $ClaudeDir 'settings.json')
    Unregister-Hook (Join-Path $CodexDir 'hooks.json')
    $stamp = Get-StampPath
    if (Test-Path -LiteralPath $stamp) {
        Remove-Item -LiteralPath $stamp
    }
    Say "uninstalled. The skills in $(Join-Path $ClaudeDir 'skills') stay; delete the ones you do not want."
} elseif ($Sync) {
    foreach ($file in (Write-Blocks)) {
        [Console]::Out.WriteLine($file)
    }
    Copy-Skills
} elseif ($Check) {
    Assert-AgentCli
    if (Test-Contradictions (Get-Targets)) {
        exit 1
    }
} else {
    Install-TeamRules
}
