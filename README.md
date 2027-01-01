# ClimateSense

**Subject**  Programming for Data Science (R and Shiny)

**Concepts**  REST APIs, median absolute deviation, outlier detection and interpolation

Inspect indoor sensor anomalies, repair gaps and compare readings with an Open-Meteo forecast.

**[Launch the interactive dashboard](https://rishika1099.github.io/Weather-And-Sensor-Analytics/)** · [Sample CSV](sample.csv) · [Shiny source](app/app.R)

![ClimateSense with synthetic sample data](dashboard.png)

## Workflow and architecture

```mermaid
flowchart TD
    N0["Hourly readings"] --> N1["Check timestamps and spacing"] --> N2["Flag anomalies using median absolute deviation"] --> N3["Interpolate missing or flagged values"] --> N4["Compare indoor and outdoor trends"]
    N5["Open-Meteo forecast"] --> N4
    N3 --> N6["Export cleaned readings"]
```

## How R and Shiny work in this app

[app.R](app/app.R) defines the Shiny controls and the R calculations. For GitHub Pages, [build.R](build.R) exports the app with Shinylive. The browser loads webR to execute R locally. When an input changes, Shiny reruns the dashboard code and calls `analyze(data(),input)` with the current data and settings.

**Repair a gap in a sensor trace**

1. R calculates the indoor median and the median absolute deviation with `mad()`. It flags missing values and readings beyond the selected threshold.
2. With repair enabled, `approx()` estimates gaps from neighboring valid readings. At either end it uses the closest valid value.
3. Shiny displays the cleaned series. A separate JavaScript request fetches optional outdoor forecasts from Open-Meteo.

From [app.R](app/app.R#L120)

```r
flag <- is.na(d$indoor) | abs(d$indoor-med)>input$limit*spread
```

## Explore your data

Start with the built-in example, then choose **Upload CSV** to replace it. Use a UTF-8 file with a header, up to 5,000 rows and 1 MB. Download the filtered report with **Export CSV**. Reset restores the sample.

\`\`\`csv
time,indoor,outdoor
\`\`\`

Keep timestamps unique, chronological and evenly spaced. Temperature values in Celsius may be blank. The detector uses the median and scaled median absolute deviation. If the deviation is zero, every departure from the median is flagged. Linear interpolation uses reliable neighbors and carries the nearest valid reading over an endpoint. For live weather, use exactly 24 hourly rows labeled 00:00 through 23:00. Fetch weather sends the entered coordinates to [Open-Meteo](https://open-meteo.com/) and substitutes the current local day's forecast for the outdoor column. The forecast is an hourly comparison, not historical weather. Forecast provided by [Open-Meteo](https://open-meteo.com/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

## Run and test

From the project root with R 4.3 or newer, install the packages and launch the app.

\`\`\`r
install.packages(c("shiny", "shinylive"))
shiny::runApp("app")
\`\`\`

Run \`Rscript test.R\` for model, input and reactive server checks. Run \`Rscript build.R\` to export the web app into \`site/\`. Publish the contents of that directory to the root of the \`gh-pages\` branch, including \`.nojekyll\`.

The GitHub Pages version uses [Shinylive](https://github.com/posit-dev/r-shinylive) and webR to run R in the browser. First load downloads the runtime. CSV analysis takes place on the device. Local Shiny sessions process data on the machine running R.

Created as an applied extension of Programming for Data Science coursework. All bundled examples are synthetic.
