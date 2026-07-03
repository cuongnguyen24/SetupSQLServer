# Uninstall SQL Server + SSMS

Tool nay dung de go manh tay:

- SQL Server instance theo `InstanceName` trong `..\config\CustomerSettings.json`
- cac package SQL Server 2022 con sot lai trong Programs and Features / Windows Installer
- SSMS neu da cai
- thu muc du lieu / log / tempdb / backup
- thu muc chuong trinh SQL / SSMS con sot lai

Tool nay huong toi server test de dua may ve trang thai gan nhu "chua tung cai".

## Cach dung

Chay:

```text
Uninstall-SQLServer-SSMS.bat
```

bang quyen Administrator.

## Luu y

- Neu co media SQL offline, tool se dung `setup.exe` de go instance truoc.
- Neu khong co media hoac service da mat, tool van tiep tuc go sau cac package SQL Server 2022 bang Windows Installer.
- Tool mac dinh giu lai Microsoft ODBC/OLE DB Driver for SQL Server vi cac driver nay khong gay loi cai SQL Engine.
- Tool SE XOA DU LIEU trong cac thu muc data/log/tempdb/backup da cau hinh.
- Tool cung thu xoa thu muc chuong trinh SQL / SSMS con sot lai sau khi uninstall.
- Chi dung cho server test ma ban chap nhan mat het database, log, backup va file con lai.
- Tool ghi log vao `UninstallAll\logs\`.
