# Assets

`who-logo.jpg` is the official WHO logo placed at the top left of every daily
sitrep. Don't replace it with a version from a third-party logo site, and don't
edit, recolour or crop it. The WHO emblem is reserved for official WHO
products.

The daily-sitrep skill copies this file into `outputs/<report>/assets/`, next
to the report `.qmd`, at render time. If the file is missing, the report
renders without a logo and flags it.
