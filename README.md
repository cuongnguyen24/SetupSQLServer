# Setup SQL Server + SSMS

## Cach dung

Chay file:

```text
Setup-SQLServer.bat
```

bang quyen Administrator.

Tool se:

- bo qua cac buoc da cai roi
- uu tien bo cai offline
- khong co media thi bao dung thu muc can bo vao
- ghi tat ca log vao mot file trong `logs\`

## Luu y

- Neu `SQL Engine` da ton tai, tool se skip buoc tim media va buoc cai engine.
- Neu `SSMS` da ton tai, tool se skip buoc cai SSMS.
- Ban dat media SQL/SSMS nao vao thu muc `offline` thi tool se cai theo media do.
- Voi SQL Server, dat dung media SQL Server 2022 vao `installers\offline\SQLServer2022Offline`; tool se bo qua media co dau hieu SQL Server 2025.
- `ConfigurationFile.ini` la template goc, con file thuc te de SQL Setup dung la `config\ConfigurationFile.generated.ini`.
