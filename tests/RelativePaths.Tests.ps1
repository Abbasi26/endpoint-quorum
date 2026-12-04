BeforeAll {
    $script:ModuleRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $script:ModuleRoot 'Quorum.psd1') -Force
}

Describe 'Paths relative to the PowerShell location' {
    BeforeEach {
        $script:Work = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:Work | Out-Null
        Push-Location -LiteralPath $script:Work
    }

    AfterEach {
        Pop-Location
    }

    It 'writes demo reports to a new relative output directory' {
        $result = Invoke-Quorum -Demo -OutputPath './quorum-out' 6>$null
        $expected = Join-Path $script:Work 'quorum-out'

        $result.OutputPath | Should -Be $expected
        foreach ($name in @('Quorum-Report.html', 'Quorum-Summary.md', 'Quorum-Findings.csv', 'Quorum-Findings.json')) {
            Test-Path -LiteralPath (Join-Path $expected $name) -PathType Leaf | Should -BeTrue
        }
    }

    It 'writes identity demo reports to a new relative output directory' {
        $result = Invoke-QuorumIdentityCheck -Demo -OutputPath './identity-out' 6>$null
        $expected = Join-Path $script:Work 'identity-out'

        $result.OutputPath | Should -Be $expected
        foreach ($name in @('Quorum-IdentityFindings.json', 'Quorum-IdentityFindings.csv', 'Quorum-IdentitySummary.md')) {
            Test-Path -LiteralPath (Join-Path $expected $name) -PathType Leaf | Should -BeTrue
        }
    }

    It 'reads a relative demo inventory path' {
        Copy-Item -LiteralPath (Join-Path $script:ModuleRoot 'data/demo-inventory.json') -Destination './inventory.json'

        $result = Invoke-Quorum -Demo -DemoDataPath './inventory.json' -OutputPath './demo-import-out' 6>$null

        $result.FindingCount | Should -BeGreaterThan 0
        $result.JsonPath | Should -Be (Join-Path (Join-Path $script:Work 'demo-import-out') 'Quorum-Findings.json')
        Test-Path -LiteralPath $result.JsonPath -PathType Leaf | Should -BeTrue
    }

    It 'reads a relative offline inventory path' {
        Copy-Item -LiteralPath (Join-Path $script:ModuleRoot 'data/demo-inventory.json') -Destination './inventory.json'

        $result = Invoke-Quorum -InventoryPath './inventory.json' -OutputPath './import-out' 6>$null

        $result.Mode | Should -Be 'Import'
        $result.FindingCount | Should -BeGreaterThan 0
        $result.JsonPath | Should -Be (Join-Path (Join-Path $script:Work 'import-out') 'Quorum-Findings.json')
        Test-Path -LiteralPath $result.JsonPath -PathType Leaf | Should -BeTrue
    }

    It 'reads a relative identity export path' {
        Copy-Item -LiteralPath (Join-Path $script:ModuleRoot 'data/demo-identity/userRegistrationDetails.json') -Destination './registrations.json'

        $result = Invoke-QuorumIdentityCheck -RegistrationDetailsPath './registrations.json' -OutputPath './identity-import-out' 6>$null

        $result.FindingCount | Should -BeGreaterThan 0
        $result.JsonPath | Should -Be (Join-Path (Join-Path $script:Work 'identity-import-out') 'Quorum-IdentityFindings.json')
        Test-Path -LiteralPath $result.JsonPath -PathType Leaf | Should -BeTrue
    }

    It 'lints rules from a relative directory' {
        Copy-Item -LiteralPath (Join-Path $script:ModuleRoot 'rules') -Destination './rules' -Recurse

        Test-QuorumRule -Path './rules' -Quiet | Should -BeTrue
    }
}
