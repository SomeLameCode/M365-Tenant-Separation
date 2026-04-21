#Requires -Version 7.0

<#
.SYNOPSIS
    Read-only snapshot of all Azure networking resources across all [Client] subscriptions.

.DESCRIPTION
    READ-ONLY. Makes no changes to the tenancy.

    Connects to Azure and loops every subscription visible to the signed-in account.
    For each subscription it collects 13 networking resource types and exports one CSV
    per resource type to a timestamped output folder. Every CSV includes a SubscriptionName
    column so data from all subscriptions is comparable in a single file.

    Resource types collected:
      1.  networking-vnets.csv              -- Virtual networks
      2.  networking-subnets.csv            -- Subnets (derived from VNets)
      3.  networking-vnet-peerings.csv      -- VNet peerings (derived from VNets)
      4.  networking-nsgs.csv               -- Network security groups
      5.  networking-nsg-rules.csv          -- NSG rules (custom + default, derived from NSGs)
      6.  networking-vpn-gateways.csv       -- Virtual network gateways (VPN / ExpressRoute)
      7.  networking-bastions.csv           -- Azure Bastion hosts
      8.  networking-public-ips.csv         -- Public IP addresses
      9.  networking-route-tables.csv       -- Route tables
     10.  networking-routes.csv             -- Routes (derived from route tables)
     11.  networking-private-endpoints.csv  -- Private endpoints
     12.  networking-firewalls.csv          -- Azure Firewalls
     13.  networking-private-dns-zones.csv  -- Private DNS zones + VNet links

    Requires Az.Accounts, Az.Network, Az.PrivateDns (script installs if missing).

.PARAMETER TenantId
    Entra tenant ID (GUID) of the [Client] tenant. Optional -- if omitted, Azure will
    sign you in to your default tenant. Supply it to ensure you land in the correct tenant
    when the signed-in account has access to multiple tenancies.

.EXAMPLE
    # Sign in to default tenant
    .\Get-DstAzureNetworking.ps1

.EXAMPLE
    # Sign in scoped to a specific tenant
    .\Get-DstAzureNetworking.ps1 -TenantId ""

.NOTES
    Prerequisites:
      - PowerShell 7+
      - Az.Accounts, Az.Network, Az.PrivateDns (script will offer to install if missing)
      - Reader role on each subscription

    Output lands in .\output\YYYYMMDD-HHmmss\ relative to the current working directory.
    Sign in as: admin2@[destination-tenant].onmicrosoft.com
#>

[CmdletBinding()]
param(
    [string] $TenantId = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# -- Helpers ------------------------------------------------------------------

function Write-Step ([string]$msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Info ([string]$msg) { Write-Host "    $msg" }
function Write-Warn ([string]$msg) { Write-Warning "    $msg" }

# -- Step 1: Prerequisites ----------------------------------------------------

Write-Step "Checking prerequisites"

$requiredMods = @('Az.Accounts', 'Az.Network', 'Az.PrivateDns')
$missing = $requiredMods | Where-Object { -not (Get-Module $_ -ListAvailable) }

if ($missing) {
    Write-Info "Missing modules: $($missing -join ', ')"
    Write-Info "Installing Az module (includes all required submodules)..."
    Install-Module Az -Scope CurrentUser -Force -AllowClobber
}

foreach ($mod in $requiredMods) {
    Import-Module $mod -ErrorAction Stop
    Write-Info "$mod : OK"
}

# -- Step 2: Output folder ----------------------------------------------------

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$outputDir = Join-Path (Get-Location) "output\$timestamp"
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
Write-Info "Output directory: $outputDir"

# Accumulators - one array per resource type (populated across all subscriptions)
$allVnets           = [System.Collections.Generic.List[PSCustomObject]]::new()
$allSubnets         = [System.Collections.Generic.List[PSCustomObject]]::new()
$allPeerings        = [System.Collections.Generic.List[PSCustomObject]]::new()
$allNsgs            = [System.Collections.Generic.List[PSCustomObject]]::new()
$allNsgRules        = [System.Collections.Generic.List[PSCustomObject]]::new()
$allVpnGateways     = [System.Collections.Generic.List[PSCustomObject]]::new()
$allBastions        = [System.Collections.Generic.List[PSCustomObject]]::new()
$allPublicIps       = [System.Collections.Generic.List[PSCustomObject]]::new()
$allRouteTables     = [System.Collections.Generic.List[PSCustomObject]]::new()
$allRoutes          = [System.Collections.Generic.List[PSCustomObject]]::new()
$allPrivateEps      = [System.Collections.Generic.List[PSCustomObject]]::new()
$allFirewalls       = [System.Collections.Generic.List[PSCustomObject]]::new()
$allPrivateDnsZones = [System.Collections.Generic.List[PSCustomObject]]::new()

# -- Step 3: Connect to Azure -------------------------------------------------

Write-Step "Connecting to Azure"
Write-Info "A browser window will open for interactive sign-in."

$connectParams = @{}
if (-not [string]::IsNullOrWhiteSpace($TenantId)) {
    $connectParams['TenantId'] = $TenantId
    Write-Info "Scoping sign-in to TenantId: $TenantId"
}

Connect-AzAccount @connectParams | Out-Null

$context = Get-AzContext
if (-not $context -or -not $context.Account) {
    throw "Azure authentication failed or was not completed. Re-run the script and sign in when prompted."
}

Write-Info "Connected as : $($context.Account.Id)"
Write-Info "Tenant       : $($context.Tenant.Id)"

# -- Step 4: Get all subscriptions --------------------------------------------

Write-Step "Reading subscriptions"

$subs = Get-AzSubscription -TenantId $context.Tenant.Id -ErrorAction SilentlyContinue |
    Where-Object { $_.State -eq 'Enabled' } |
    Sort-Object Name

if (-not $subs -or $subs.Count -eq 0) {
    throw "No enabled subscriptions returned. Check that the account has Reader access."
}

Write-Info "Subscriptions found: $($subs.Count)"
$subs | ForEach-Object { Write-Info "  - $($_.Name) ($($_.Id))" }

# -- Step 5: Loop each subscription -------------------------------------------

foreach ($sub in $subs) {
    $subName = $sub.Name
    $subId   = $sub.Id

    Write-Step "Subscription: $subName"
    Set-AzContext -SubscriptionId $subId -TenantId $context.Tenant.Id | Out-Null

    # ---- 5.1 Virtual Networks -----------------------------------------------

    Write-Info "Reading virtual networks..."
    try {
        $vnets = @(Get-AzVirtualNetwork -ErrorAction SilentlyContinue)
        if ($vnets) {
            Write-Info "  VNets found: $($vnets.Count)"
            foreach ($vnet in $vnets) {
                $allVnets.Add([PSCustomObject]@{
                    SubscriptionName     = $subName
                    SubscriptionId       = $subId
                    ResourceGroupName    = $vnet.ResourceGroupName
                    Name                 = $vnet.Name
                    Location             = $vnet.Location
                    AddressSpace         = ($vnet.AddressSpace.AddressPrefixes -join ';')
                    DnsServers           = ($vnet.DhcpOptions.DnsServers -join ';')
                    EnableDdosProtection = $vnet.EnableDdosProtection
                })

                # ---- 5.2 Subnets (derived from VNets) -----------------------
                foreach ($subnet in $vnet.Subnets) {
                    $nsgName  = if ($subnet.NetworkSecurityGroup) {
                        ($subnet.NetworkSecurityGroup.Id -split '/')[-1]
                    } else { '' }
                    $rtName   = if ($subnet.RouteTable) {
                        ($subnet.RouteTable.Id -split '/')[-1]
                    } else { '' }
                    $svcEps   = ($subnet.ServiceEndpoints | ForEach-Object { $_.Service }) -join ';'
                    $delegs   = ($subnet.Delegations | ForEach-Object { $_.ServiceName }) -join ';'

                    $allSubnets.Add([PSCustomObject]@{
                        SubscriptionName                  = $subName
                        SubscriptionId                    = $subId
                        ResourceGroupName                 = $vnet.ResourceGroupName
                        VNetName                          = $vnet.Name
                        SubnetName                        = $subnet.Name
                        AddressPrefix                     = ($subnet.AddressPrefix -join ';')
                        NsgName                           = $nsgName
                        RouteTableName                    = $rtName
                        ServiceEndpoints                  = $svcEps
                        Delegations                       = $delegs
                        PrivateEndpointNetworkPolicies    = $subnet.PrivateEndpointNetworkPolicies
                    })
                }

                # ---- 5.3 VNet Peerings (derived from VNets) -----------------
                foreach ($peer in $vnet.VirtualNetworkPeerings) {
                    $remoteSpace = ($peer.RemoteVirtualNetworkAddressSpace.AddressPrefixes -join ';')

                    $allPeerings.Add([PSCustomObject]@{
                        SubscriptionName        = $subName
                        SubscriptionId          = $subId
                        ResourceGroupName       = $vnet.ResourceGroupName
                        VNetName                = $vnet.Name
                        PeeringName             = $peer.Name
                        PeeringState            = $peer.PeeringState
                        RemoteVNetId            = $peer.RemoteVirtualNetwork.Id
                        RemoteAddressSpace      = $remoteSpace
                        AllowVNetAccess         = $peer.AllowVirtualNetworkAccess
                        AllowForwardedTraffic   = $peer.AllowForwardedTraffic
                        AllowGatewayTransit     = $peer.AllowGatewayTransit
                        UseRemoteGateways       = $peer.UseRemoteGateways
                    })
                }
            }
        } else {
            Write-Info "  No VNets found in $subName"
        }
    } catch {
        Write-Warn "  Could not read VNets in $subName : $($_.Exception.Message)"
    }

    # ---- 5.4 Network Security Groups ----------------------------------------

    Write-Info "Reading NSGs..."
    try {
        $nsgs = @(Get-AzNetworkSecurityGroup -ErrorAction SilentlyContinue)
        if ($nsgs) {
            Write-Info "  NSGs found: $($nsgs.Count)"
            foreach ($nsg in $nsgs) {
                $assocSubnets = ($nsg.Subnets | ForEach-Object { ($_.Id -split '/')[-1] }) -join ';'

                $allNsgs.Add([PSCustomObject]@{
                    SubscriptionName    = $subName
                    SubscriptionId      = $subId
                    ResourceGroupName   = $nsg.ResourceGroupName
                    Name                = $nsg.Name
                    Location            = $nsg.Location
                    AssociatedSubnets   = $assocSubnets
                    AssociatedNicCount  = $nsg.NetworkInterfaces.Count
                })

                # ---- 5.5 NSG Rules ------------------------------------------
                foreach ($rule in ($nsg.SecurityRules + $nsg.DefaultSecurityRules)) {
                    $allNsgRules.Add([PSCustomObject]@{
                        SubscriptionName        = $subName
                        SubscriptionId          = $subId
                        NsgResourceGroup        = $nsg.ResourceGroupName
                        NsgName                 = $nsg.Name
                        RuleType                = if ($nsg.DefaultSecurityRules -contains $rule) { 'Default' } else { 'Custom' }
                        RuleName                = $rule.Name
                        Direction               = $rule.Direction
                        Priority                = $rule.Priority
                        Protocol                = $rule.Protocol
                        SourceAddressPrefix     = ($rule.SourceAddressPrefix -join ';')
                        SourcePortRange         = ($rule.SourcePortRange -join ';')
                        DestinationAddressPrefix = ($rule.DestinationAddressPrefix -join ';')
                        DestinationPortRange    = ($rule.DestinationPortRange -join ';')
                        Access                  = $rule.Access
                    })
                }
            }
        } else {
            Write-Info "  No NSGs found in $subName"
        }
    } catch {
        Write-Warn "  Could not read NSGs in $subName : $($_.Exception.Message)"
    }

    # ---- 5.6 VPN / ER Gateways ----------------------------------------------
    # Get-AzVirtualNetworkGateway requires -ResourceGroupName; use Get-AzResource
    # to discover all instances first, then fetch each by name + RG.

    Write-Info "Reading VPN/ER gateways..."
    try {
        $gwResources = Get-AzResource -ResourceType 'Microsoft.Network/virtualNetworkGateways' -ErrorAction SilentlyContinue
        $gws = @(foreach ($r in $gwResources) {
            Get-AzVirtualNetworkGateway -Name $r.Name -ResourceGroupName $r.ResourceGroupName -ErrorAction SilentlyContinue
        })
        if ($gws) {
            Write-Info "  Gateways found: $($gws.Count)"
            foreach ($gw in $gws) {
                $pubIps    = ($gw.IpConfigurations | ForEach-Object {
                    if ($_.PublicIpAddress) { ($_.PublicIpAddress.Id -split '/')[-1] } else { '' }
                } | Where-Object { $_ }) -join ';'

                $p2sPool   = ''
                $tunnelType = ''
                $vpnAuth   = ''
                if ($gw.VpnClientConfiguration) {
                    $p2sPool    = ($gw.VpnClientConfiguration.VpnClientAddressPool.AddressPrefixes -join ';')
                    $tunnelType = ($gw.VpnClientConfiguration.VpnClientProtocols -join ';')
                    $vpnAuth    = ($gw.VpnClientConfiguration.VpnAuthenticationTypes -join ';')
                }

                $allVpnGateways.Add([PSCustomObject]@{
                    SubscriptionName    = $subName
                    SubscriptionId      = $subId
                    ResourceGroupName   = $gw.ResourceGroupName
                    Name                = $gw.Name
                    Location            = $gw.Location
                    GatewayType         = $gw.GatewayType
                    VpnType             = $gw.VpnType
                    SkuName             = $gw.Sku.Name
                    SkuTier             = $gw.Sku.Tier
                    ActiveActive        = $gw.ActiveActive
                    EnableBgp           = $gw.EnableBgp
                    PublicIpAddresses   = $pubIps
                    P2SAddressPool      = $p2sPool
                    TunnelType          = $tunnelType
                    VpnAuthTypes        = $vpnAuth
                })
            }
        } else {
            Write-Info "  No VPN/ER gateways found in $subName"
        }
    } catch {
        Write-Warn "  Could not read gateways in $subName : $($_.Exception.Message)"
    }

    # ---- 5.7 Bastion Hosts --------------------------------------------------
    # Get-AzBastion requires -ResourceGroupName; enumerate via Get-AzResource first.

    Write-Info "Reading Bastion hosts..."
    try {
        $bastionResources = Get-AzResource -ResourceType 'Microsoft.Network/bastionHosts' -ErrorAction SilentlyContinue
        $bastions = @(foreach ($r in $bastionResources) {
            Get-AzBastion -Name $r.Name -ResourceGroupName $r.ResourceGroupName -ErrorAction SilentlyContinue
        })
        if ($bastions) {
            Write-Info "  Bastions found: $($bastions.Count)"
            foreach ($b in $bastions) {
                $pubIpName = if ($b.IpConfigurations -and $b.IpConfigurations[0].PublicIpAddress) {
                    ($b.IpConfigurations[0].PublicIpAddress.Id -split '/')[-1]
                } else { '' }

                $subnetRef = if ($b.IpConfigurations -and $b.IpConfigurations[0].Subnet) {
                    $b.IpConfigurations[0].Subnet.Id
                } else { '' }

                $vnetName = if ($subnetRef) {
                    ($subnetRef -split '/')[8]
                } else { '' }

                $allBastions.Add([PSCustomObject]@{
                    SubscriptionName    = $subName
                    SubscriptionId      = $subId
                    ResourceGroupName   = $b.ResourceGroupName
                    Name                = $b.Name
                    Location            = $b.Location
                    SkuName             = $b.Sku.Name
                    PublicIpName        = $pubIpName
                    VNetName            = $vnetName
                    SubnetRef           = $subnetRef
                })
            }
        } else {
            Write-Info "  No Bastion hosts found in $subName"
        }
    } catch {
        Write-Warn "  Could not read Bastion hosts in $subName : $($_.Exception.Message)"
    }

    # ---- 5.8 Public IP Addresses --------------------------------------------

    Write-Info "Reading public IP addresses..."
    try {
        $pips = @(Get-AzPublicIpAddress -ErrorAction SilentlyContinue)
        if ($pips) {
            Write-Info "  Public IPs found: $($pips.Count)"
            foreach ($pip in $pips) {
                $assocType = ''
                $assocName = ''
                if ($pip.IpConfiguration) {
                    $ipConfigId = $pip.IpConfiguration.Id
                    # e.g. .../virtualNetworkGateways/mygw/ipConfigurations/...
                    $parts = $ipConfigId -split '/'
                    $resTypeIdx = $parts.IndexOf('providers') + 2
                    if ($resTypeIdx -gt 1 -and $resTypeIdx -lt $parts.Count) {
                        $assocType = $parts[$resTypeIdx]
                        $assocName = $parts[$resTypeIdx + 1]
                    }
                }

                $allPublicIps.Add([PSCustomObject]@{
                    SubscriptionName      = $subName
                    SubscriptionId        = $subId
                    ResourceGroupName     = $pip.ResourceGroupName
                    Name                  = $pip.Name
                    Location              = $pip.Location
                    SkuName               = $pip.Sku.Name
                    AllocationMethod      = $pip.PublicIpAllocationMethod
                    IpAddress             = $pip.IpAddress
                    DomainNameLabel       = $(if ($pip.DnsSettings) { $pip.DnsSettings.DomainNameLabel } else { '' })
                    AssociatedResourceType = $assocType
                    AssociatedResourceName = $assocName
                })
            }
        } else {
            Write-Info "  No public IPs found in $subName"
        }
    } catch {
        Write-Warn "  Could not read public IPs in $subName : $($_.Exception.Message)"
    }

    # ---- 5.9 Route Tables ---------------------------------------------------

    Write-Info "Reading route tables..."
    try {
        $rts = @(Get-AzRouteTable -ErrorAction SilentlyContinue)
        if ($rts) {
            Write-Info "  Route tables found: $($rts.Count)"
            foreach ($rt in $rts) {
                $assocSubnets = ($rt.Subnets | ForEach-Object { ($_.Id -split '/')[-1] }) -join ';'

                $allRouteTables.Add([PSCustomObject]@{
                    SubscriptionName          = $subName
                    SubscriptionId            = $subId
                    ResourceGroupName         = $rt.ResourceGroupName
                    Name                      = $rt.Name
                    Location                  = $rt.Location
                    DisableBgpRoutePropagation = $rt.DisableBgpRoutePropagation
                    AssociatedSubnets         = $assocSubnets
                })

                # ---- 5.10 Routes (derived from route tables) ----------------
                foreach ($route in $rt.Routes) {
                    $allRoutes.Add([PSCustomObject]@{
                        SubscriptionName    = $subName
                        SubscriptionId      = $subId
                        RouteTableRG        = $rt.ResourceGroupName
                        RouteTableName      = $rt.Name
                        RouteName           = $route.Name
                        AddressPrefix       = $route.AddressPrefix
                        NextHopType         = $route.NextHopType
                        NextHopIpAddress    = $route.NextHopIpAddress
                    })
                }
            }
        } else {
            Write-Info "  No route tables found in $subName"
        }
    } catch {
        Write-Warn "  Could not read route tables in $subName : $($_.Exception.Message)"
    }

    # ---- 5.11 Private Endpoints ---------------------------------------------

    Write-Info "Reading private endpoints..."
    try {
        $pes = @(Get-AzPrivateEndpoint -ErrorAction SilentlyContinue)
        if ($pes) {
            Write-Info "  Private endpoints found: $($pes.Count)"
            foreach ($pe in $pes) {
                $plrId   = ''
                $groupIds = ''
                if ($pe.PrivateLinkServiceConnections -and $pe.PrivateLinkServiceConnections.Count -gt 0) {
                    $conn    = $pe.PrivateLinkServiceConnections[0]
                    $plrId   = $conn.PrivateLinkServiceId
                    $groupIds = ($conn.GroupIds -join ';')
                } elseif ($pe.ManualPrivateLinkServiceConnections -and $pe.ManualPrivateLinkServiceConnections.Count -gt 0) {
                    $conn    = $pe.ManualPrivateLinkServiceConnections[0]
                    $plrId   = $conn.PrivateLinkServiceId
                    $groupIds = ($conn.GroupIds -join ';')
                }

                $privateIp  = ''
                $subnetName = ''
                if ($pe.NetworkInterfaces -and $pe.NetworkInterfaces.Count -gt 0) {
                    $nic = Get-AzNetworkInterface -ResourceId $pe.NetworkInterfaces[0].Id -ErrorAction SilentlyContinue
                    if ($nic) {
                        $privateIp = $nic.IpConfigurations[0].PrivateIpAddress
                        if ($nic.IpConfigurations[0].Subnet) {
                            $subnetName = ($nic.IpConfigurations[0].Subnet.Id -split '/')[-1]
                        }
                    }
                }

                $dnsZoneGroup = ''
                $pdzg = $pe.PSObject.Properties['PrivateDnsZoneGroups']
                if ($pdzg -and $pdzg.Value -and $pdzg.Value.Count -gt 0) {
                    $dnsZoneGroup = $pdzg.Value[0].Name
                }

                $allPrivateEps.Add([PSCustomObject]@{
                    SubscriptionName        = $subName
                    SubscriptionId          = $subId
                    ResourceGroupName       = $pe.ResourceGroupName
                    Name                    = $pe.Name
                    Location                = $pe.Location
                    PrivateLinkResourceId   = $plrId
                    GroupIds                = $groupIds
                    PrivateIpAddress        = $privateIp
                    SubnetName              = $subnetName
                    DnsZoneGroupName        = $dnsZoneGroup
                })
            }
        } else {
            Write-Info "  No private endpoints found in $subName"
        }
    } catch {
        Write-Warn "  Could not read private endpoints in $subName : $($_.Exception.Message)"
    }

    # ---- 5.12 Azure Firewalls -----------------------------------------------
    # Get-AzFirewall requires -ResourceGroupName; enumerate via Get-AzResource first.

    Write-Info "Reading Azure Firewalls..."
    try {
        $fwResources = @(Get-AzResource -ResourceType 'Microsoft.Network/azureFirewalls' -ErrorAction SilentlyContinue)
        $fws = @(foreach ($r in $fwResources) {
            Get-AzFirewall -Name $r.Name -ResourceGroupName $r.ResourceGroupName -ErrorAction SilentlyContinue
        })
        if ($fws.Count -gt 0) {
            Write-Info "  Firewalls found: $($fws.Count)"
            foreach ($fw in $fws) {
                $fwIpConfigs = @($fw.IpConfigurations)
                $privIp  = if ($fwIpConfigs.Count -gt 0) { $fwIpConfigs[0].PrivateIpAddress } else { '' }
                $pubIps  = ($fwIpConfigs | ForEach-Object {
                    if ($_.PublicIpAddress) { ($_.PublicIpAddress.Id -split '/')[-1] } else { '' }
                } | Where-Object { $_ }) -join ';'

                $fwPolicyId = if ($fw.FirewallPolicy) { $fw.FirewallPolicy.Id } else { '' }
                $skuName    = if ($fw.Sku) { $fw.Sku.Name } else { '' }
                $skuTier    = if ($fw.Sku) { $fw.Sku.Tier } else { '' }

                $allFirewalls.Add([PSCustomObject]@{
                    SubscriptionName    = $subName
                    SubscriptionId      = $subId
                    ResourceGroupName   = $fw.ResourceGroupName
                    Name                = $fw.Name
                    Location            = $fw.Location
                    SkuName             = $skuName
                    SkuTier             = $skuTier
                    ThreatIntelMode     = $fw.ThreatIntelMode
                    FirewallPolicyId    = $fwPolicyId
                    PrivateIpAddress    = $privIp
                    PublicIpAddresses   = $pubIps
                })
            }
        } else {
            Write-Info "  No Azure Firewalls found in $subName"
        }
    } catch {
        Write-Warn "  Could not read firewalls in $subName : $($_.Exception.Message)"
    }

    # ---- 5.13 Private DNS Zones ---------------------------------------------

    Write-Info "Reading Private DNS zones..."
    try {
        $dnsZones = @(Get-AzPrivateDnsZone -ErrorAction SilentlyContinue)
        if ($dnsZones) {
            Write-Info "  Private DNS zones found: $($dnsZones.Count)"
            foreach ($zone in $dnsZones) {
                $links = Get-AzPrivateDnsVirtualNetworkLink -ZoneName $zone.Name -ResourceGroupName $zone.ResourceGroupName -ErrorAction SilentlyContinue
                $linkedVnets = ($links | ForEach-Object { ($_.VirtualNetworkId -split '/')[-1] }) -join ';'

                $allPrivateDnsZones.Add([PSCustomObject]@{
                    SubscriptionName    = $subName
                    SubscriptionId      = $subId
                    ResourceGroupName   = $zone.ResourceGroupName
                    ZoneName            = $zone.Name
                    NumberOfRecordSets  = $zone.NumberOfRecordSets
                    LinkedVNetNames     = $linkedVnets
                })
            }
        } else {
            Write-Info "  No Private DNS zones found in $subName"
        }
    } catch {
        Write-Warn "  Could not read Private DNS zones in $subName : $($_.Exception.Message)"
    }
}

# -- Step 6: Export all CSVs --------------------------------------------------

Write-Step "Exporting CSVs"

$exports = @(
    @{ Data = $allVnets;           File = 'networking-vnets.csv' }
    @{ Data = $allSubnets;         File = 'networking-subnets.csv' }
    @{ Data = $allPeerings;        File = 'networking-vnet-peerings.csv' }
    @{ Data = $allNsgs;            File = 'networking-nsgs.csv' }
    @{ Data = $allNsgRules;        File = 'networking-nsg-rules.csv' }
    @{ Data = $allVpnGateways;     File = 'networking-vpn-gateways.csv' }
    @{ Data = $allBastions;        File = 'networking-bastions.csv' }
    @{ Data = $allPublicIps;       File = 'networking-public-ips.csv' }
    @{ Data = $allRouteTables;     File = 'networking-route-tables.csv' }
    @{ Data = $allRoutes;          File = 'networking-routes.csv' }
    @{ Data = $allPrivateEps;      File = 'networking-private-endpoints.csv' }
    @{ Data = $allFirewalls;       File = 'networking-firewalls.csv' }
    @{ Data = $allPrivateDnsZones; File = 'networking-private-dns-zones.csv' }
)

$outputFiles = @()

foreach ($exp in $exports) {
    $path = Join-Path $outputDir $exp.File
    if ($exp.Data.Count -gt 0) {
        $exp.Data | Export-Csv -Path $path -NoTypeInformation -Encoding UTF8
        Write-Info "Saved: $($exp.File) ($($exp.Data.Count) rows)"
        $outputFiles += [PSCustomObject]@{ File = $exp.File; Rows = $exp.Data.Count }
    } else {
        Write-Info "Skipped (0 rows): $($exp.File)"
        $outputFiles += [PSCustomObject]@{ File = $exp.File; Rows = 0 }
    }
}

# -- Disconnect ---------------------------------------------------------------

try { Disconnect-AzAccount | Out-Null } catch { <# ignore cleanup errors #> }

# -- Summary ------------------------------------------------------------------

$fileList = ($outputFiles | ForEach-Object {
    "  {0,-45} {1,5} rows" -f $_.File, $_.Rows
}) -join "`n"

Write-Host @"

==============================================================
  Get-DstAzureNetworking complete -- $timestamp
==============================================================
  Connected as  : $($context.Account.Id)
  Tenant        : $($context.Tenant.Id)
  Subscriptions : $($subs.Count)
  Output folder : $outputDir

  File                                          Rows
  ---------------------------------------------  ----
$fileList

  NOTE: If a resource type shows 0 rows for all subscriptions,
  the signed-in account may lack Reader access on those
  resource providers, or the resource type is not deployed.
==============================================================
"@
