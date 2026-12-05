Set-StrictMode -Version 1.0

function Get-QuorumRemediationSentenceCount {
    param([AllowNull()][string]$Remediation)

    if ([string]::IsNullOrWhiteSpace($Remediation)) { return [int]0 }

    $text = [regex]::Replace($Remediation.Trim(), '\s+', ' ')
    $count = 0
    $segmentStart = 0
    foreach ($boundary in [regex]::Matches($text, '[.!?]+(?=\s|$)')) {
        $tokenStart = 0
        if ($boundary.Index -gt 0) {
            $space = $text.LastIndexOf(' ', $boundary.Index - 1)
            if ($space -ge 0) { $tokenStart = $space + 1 }
        }
        $tokenLength = $boundary.Index + $boundary.Length - $tokenStart
        $token = $text.Substring($tokenStart, $tokenLength)
        if ($boundary.Value -eq '.' -and $token -match '^(?:\p{L}\.){2,}$') { continue }

        $segment = $text.Substring($segmentStart, $boundary.Index - $segmentStart)
        if ($segment -match '[\p{L}\p{N}]') {
            $count++
            $segmentStart = $boundary.Index + $boundary.Length
        }
    }
    return [int]$count
}
