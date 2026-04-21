@echo off
:: ============================================================
:: DNS Check Script - [client-domain]
:: Queries via Google DNS ([IP-REDACTED])
:: Output saved to dns_results_[client].txt
:: ============================================================

set DOMAIN=[client-domain]
set DNS=[IP-REDACTED]
set OUTFILE=dns_results_[client].txt

echo DNS Check Results - %DOMAIN% > %OUTFILE%
echo Generated: %DATE% %TIME% >> %OUTFILE%
echo Using DNS Server: %DNS% >> %OUTFILE%
echo ============================================================ >> %OUTFILE%

echo.
echo Running DNS checks for %DOMAIN% via %DNS% ...
echo.

:: --- MX Records ---
echo. >> %OUTFILE%
echo [MX RECORDS - Mail Routing] >> %OUTFILE%
echo ------------------------------------------------------------ >> %OUTFILE%
nslookup -type=MX %DOMAIN% %DNS% >> %OUTFILE% 2>&1

:: --- SPF / TXT Records ---
echo. >> %OUTFILE%
echo [TXT RECORDS - SPF / Domain Verifications] >> %OUTFILE%
echo ------------------------------------------------------------ >> %OUTFILE%
nslookup -type=TXT %DOMAIN% %DNS% >> %OUTFILE% 2>&1

:: --- DMARC ---
echo. >> %OUTFILE%
echo [DMARC RECORD] >> %OUTFILE%
echo ------------------------------------------------------------ >> %OUTFILE%
nslookup -type=TXT _dmarc.%DOMAIN% %DNS% >> %OUTFILE% 2>&1

:: --- DKIM Selectors ---
echo. >> %OUTFILE%
echo [DKIM - M365 Selector 1] >> %OUTFILE%
echo ------------------------------------------------------------ >> %OUTFILE%
nslookup -type=TXT selector1._domainkey.%DOMAIN% %DNS% >> %OUTFILE% 2>&1

echo. >> %OUTFILE%
echo [DKIM - M365 Selector 2] >> %OUTFILE%
echo ------------------------------------------------------------ >> %OUTFILE%
nslookup -type=TXT selector2._domainkey.%DOMAIN% %DNS% >> %OUTFILE% 2>&1

echo. >> %OUTFILE%
echo [DKIM - Mimecast Selector] >> %OUTFILE%
echo ------------------------------------------------------------ >> %OUTFILE%
nslookup -type=TXT mimecast._domainkey.%DOMAIN% %DNS% >> %OUTFILE% 2>&1

:: --- NS Records ---
echo. >> %OUTFILE%
echo [NS RECORDS - Authoritative Nameservers] >> %OUTFILE%
echo ------------------------------------------------------------ >> %OUTFILE%
nslookup -type=NS %DOMAIN% %DNS% >> %OUTFILE% 2>&1

:: --- SOA Record ---
echo. >> %OUTFILE%
echo [SOA RECORD - Zone Authority / TTL Info] >> %OUTFILE%
echo ------------------------------------------------------------ >> %OUTFILE%
nslookup -type=SOA %DOMAIN% %DNS% >> %OUTFILE% 2>&1

:: --- Autodiscover ---
echo. >> %OUTFILE%
echo [AUTODISCOVER CNAME] >> %OUTFILE%
echo ------------------------------------------------------------ >> %OUTFILE%
nslookup -type=CNAME autodiscover.%DOMAIN% %DNS% >> %OUTFILE% 2>&1

:: --- Done ---
echo. >> %OUTFILE%
echo ============================================================ >> %OUTFILE%
echo END OF DNS CHECK >> %OUTFILE%

echo.
echo Done! Results saved to: %OUTFILE%
echo.
pause
