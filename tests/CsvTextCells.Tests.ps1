BeforeAll {
    $script:Repo = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $script:Repo 'Quorum.psd1') -Force
}

Describe 'CSV text cells' {
    It 'protects imported device names in the CSV without changing JSON or normal cells' {
        $path = Join-Path $TestDrive 'inventory.json'
        $inputText = [System.IO.File]::ReadAllText((Join-Path $script:Repo 'data/demo-inventory.json'))
        [System.IO.File]::WriteAllText($path, $inputText.Replace('quiet-sensor-01', '+quiet-sensor-01'))
        $result = Invoke-Quorum -InventoryPath $path -OutputPath (Join-Path $TestDrive 'devices') 6>$null
        $csv = Import-Csv -LiteralPath $result.CsvPath
        $raw = [System.IO.File]::ReadAllText($result.JsonPath) | ConvertFrom-Json
        $raw.findings.Hostname | Should -Contain '+quiet-sensor-01'
        $csv.Hostname | Should -Contain "'+quiet-sensor-01"
        $csv.Hostname | Should -Contain 'quiet-sensor-02'
    }

    It 'protects identity labels while preserving quotes, commas and signed day counts' {
        $groups = [System.IO.File]::ReadAllText((Join-Path $script:Repo 'data/demo-identity/groups.json')) | ConvertFrom-Json
        $name = ([string][char]0x00A0) + '+Inventory, "Lab"'
        $groups.value[0].displayName = $name
        $path = Join-Path $TestDrive 'groups.json'
        [System.IO.File]::WriteAllText($path, ($groups | ConvertTo-Json -Depth 10))
        $result = Invoke-QuorumIdentityCheck -GroupsPath $path -AsOf ([datetime]'2026-11-04') -OutputPath (Join-Path $TestDrive 'identity') 6>$null
        $csv = @(Import-Csv -LiteralPath $result.CsvPath)
        $csv.DisplayName | Should -Contain ("'" + $name)
        $csv.DisplayName | Should -Contain 'Dynamic group with memberOf (Paused)'
        @($csv | Where-Object { $_.DisplayName -eq ("'" + $name) })[0].DaysUntilRetirement | Should -Be '-1'
        @($result.Findings | ForEach-Object DisplayName) | Should -Contain $name
    }
}
