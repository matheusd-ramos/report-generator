# financial-report-generator

A shell script financial report generator built for Nubank statements. It classifies transactions into categories (configurable via keywords), generates monthly, weekly, and date-range reports, and lets you set spending limits per category.

## Requirements

- `bash`
- `awk`

## Folder structure

```
.
├── repgen.sh
├── categorias.txt        # category:keyword1,keyword2,...
├── limites.txt             # category:limit (generated/edited by the script)
├── extratos/                # place your Nubank CSV exports here
└── categorias/               # auto-generated on each report
```

## Expected CSV format

The script expects the statement exported directly from the Nubank app/website, unmodified, with these columns:

```
Data,Valor,Identificador,Descrição
05/01/2026,-50.00,abc123,Supermercado Extra
20/01/2026,3000.00,def456,Salario mensal
```

- **Data** (date): `DD/MM/YYYY`
- **Valor** (amount): negative for expenses, positive for income
- **Identificador** (id): not used by the script
- **Descrição** (description): used to classify the transaction into a category

The file name also matters: the script looks for `extratos/NU_*_<MONTHYEAR>*_*.csv`, where `<MONTHYEAR>` is the uppercase month abbreviation + year (e.g. `JAN2026`) — matching Nubank's own export naming pattern (`NU_XXXXXXXX_01JAN2026_31JAN2026.csv`).

## Usage

```
./repgen.sh -m <month>/<year>                # monthly report
./repgen.sh -s <month>/<year> <week>         # weekly report (week: 1 to 4)
./repgen.sh -p <month>/<year> <month>/<year> # date-range report
./repgen.sh -c <category>                    # transactions for a category (from the last generated report)
./repgen.sh -l <category> <limit>            # set a spending limit for a category
./repgen.sh -g                               # month with the highest spending
./repgen.sh -h                               # help
```

### Example

```
./repgen.sh -m 01/2026
```

```
-----------------------------------------------------
Relatório de JAN/2026
-----------------------------------------------------
mercado              R$     -450.30
transporte           R$     -120.00
receitas             R$     3000.00
transferencias       R$        0.00
outros               R$      -80.00
-----------------------------------------------------
```

## Categories

Edit `categorias.txt` to add or adjust categories. Each line follows the format:

```
category:keyword1,keyword2,keyword3
```

Transactions that don't match any keyword fall into `outros` (others) and are logged to `itens_nao_classificados.txt`, which is useful for reviewing and refining your categories over time.

## Roadmap

- [ ] Support statements from other banks