library(shiny)
options(scipen = 10)
fmt <- function(x) format(round(x, 1), big.mark = ",", trim = TRUE, scientific = FALSE)
pct <- function(x) sprintf("%.0f%%", x * 100)
esc <- function(x) as.character(htmltools::htmlEscape(as.character(x)))

parse_data <- function(text) {
  if (!nzchar(trimws(text))) stop("Select a CSV with a header and at least one row.")
  d <- read.csv(text = text, stringsAsFactors = FALSE, check.names = FALSE,
                colClasses = "character", na.strings = c("", "NA"), strip.white = TRUE)
  names(d) <- tolower(trimws(names(d)))
  if (anyDuplicated(names(d))) stop("Each column needs a unique name.")
  if (!all(fields %in% names(d))) stop(paste("Required columns:", paste(fields, collapse = ", ")))
  if (!nrow(d) || nrow(d) > 5000) stop("Use 1 to 5,000 data rows.")
  d <- d[fields]
  for (key in fields) {
    d[[key]] <- trimws(d[[key]])
    if (key %in% numeric_fields) {
      v <- suppressWarnings(as.numeric(d[[key]]))
      if (any(!is.na(d[[key]]) & !is.finite(v))) stop(paste("Check numeric values in", key))
      d[[key]] <- v
    }
    if (!(key %in% optional) && any(is.na(d[[key]]) | d[[key]] == "")) stop(paste("Missing values in", key))
    if (any(nchar(d[[key]]) > 500, na.rm = TRUE)) stop("Limit each field to 500 characters.")
  }
  check_data(d)
}

csv_text <- function(d) {
  for (key in names(d)) if (is.character(d[[key]])) {
    d[[key]] <- sub("^([[:space:]]*[=+@-])", "'\\1", d[[key]])
  }
  paste(capture.output(write.csv(d, row.names = FALSE, na = "")), collapse = "\n")
}

# SVG charts keep text and curves sharp at different display sizes.
chart <- function(labels, values, second = NULL, line = FALSE, hide = FALSE) {
  n <- length(values)
  all <- c(values, second)
  if (!any(is.finite(all))) return(p("No readings to chart."))
  bounds <- range(c(if (!line) 0, all), finite = TRUE)
  if (diff(bounds) == 0) bounds <- bounds + c(-1, 1)
  ticks <- pretty(bounds, n = 4)
  y <- function(v) 218 - 185 * (v - min(ticks)) / diff(range(ticks))
  x <- 78 + (seq_len(n) - .5) * 600 / n
  svg <- '<svg role="img" aria-label="Chart of filtered results, with details in the report" viewBox="0 0 700 265" width="100%">'
  for (v in ticks) svg <- c(svg, sprintf('<path d="M78 %fH680" stroke="#e4e9ef"/><text x="69" y="%f" text-anchor="end">%s</text>', y(v), y(v)+5, esc(fmt(v))))
  for (i in unique(round(seq(1, n, length.out = min(n, if (hide) 5 else 7))))) {
    svg <- c(svg, sprintf('<text text-anchor="middle" x="%f" y="248">%s</text>', x[i], esc(substr(labels[i],1,10))))
  }
  series <- function(v, color, isline) {
    if (is.null(v)) return("")
    idx <- which(is.finite(v))
    if (!length(idx)) return("")
    tip <- esc(paste(labels[idx], fmt(v[idx])))
    if (!isline) {
      w <- min(55, 410/n)
      return(sprintf('<rect x="%f" y="%f" width="%f" height="%f" rx="4" fill="%s"><title>%s</title></rect>', x[idx]-w/2, pmin(y(v[idx]),y(0)), w, abs(y(v[idx])-y(0)),color,tip))
    }
    seg <- idx[idx > 1 & (idx-1) %in% idx]
    paths <- if (length(seg)) sprintf('<path d="M%f %fL%f %f" stroke="%s" stroke-width="3" fill="none"/>', x[seg-1],y(v[seg-1]),x[seg],y(v[seg]),color)
    c(paths, sprintf('<circle cx="%f" cy="%f" r="%f" fill="%s"><title>%s</title></circle>',x[idx],y(v[idx]),if(n>100) 2 else 4,color,tip))
  }
  HTML(paste(c(svg,series(values,"var(--accent)",line),series(second,"#dc742f",TRUE),"</svg>"),collapse=""))
}
metrics <- function(...) {
  vals <- list(...)
  div(class="metrics", lapply(names(vals),function(key) div(class="metric",span(key),strong(vals[[key]]))))
}
panel <- function(title, ...) div(class="panel",h3(title),...)
grid_table <- function(d) {
  div(class="scroll",tags$table(tags$thead(tags$tr(lapply(names(d),tags$th))),
    tags$tbody(lapply(seq_len(min(12,nrow(d))),function(i)
      tags$tr(lapply(d,function(v) tags$td(if(is.na(v[i])) "Missing" else if(is.numeric(v)) fmt(v[i]) else as.character(v[i]))))))))
}
report_link <- function(d, label, filename) {
  tags$a(class="action",download=filename,href=paste0("data:text/csv;charset=utf-8,",utils::URLencode(enc2utf8(csv_text(d)),reserved=TRUE)),label)
}


slug <- "Weather-And-Sensor-Analytics"
brand <- "ClimateSense"
accent <- "#08786f"
headline <- "Temperature monitor"
subtitle <- "Check indoor readings against outdoor temperatures and flag sensor problems."
fields <- c("time","indoor","outdoor")
numeric_fields <- optional <- c("indoor","outdoor")
schema <- "Use time, indoor and outdoor columns in Celsius. Order readings chronologically at equal intervals. Blank temperatures are allowed."
set.seed(19)
example <- data.frame(time=sprintf("%02d:00",0:23),indoor=round(23+2.7*sin((0:23-9)/4)+rnorm(24,0,.25),1),outdoor=round(25+6*sin((0:23-9)/4),1))
example$indoor[c(3,15,20)] <- c(NA,53,NA)
check_data <- function(d) {
  if(anyDuplicated(d$time)) stop("Remove duplicate timestamps.")
  if(nrow(d)<3) stop("Provide three or more readings.")
  d
}
controls <- tagList(numericInput("limit","Flag beyond (MAD)",3,1,10,step=.5),
 checkboxInput("repair","Interpolate flagged readings",TRUE),tags$hr(),
 h3("Outdoor forecast"),numericInput("lat","Latitude",12.92,-90,90),
 numericInput("lon","Longitude",79.13,-180,180),
 tags$button(id="forecast",type="button",class="btn","Fetch weather"),
 p(id="weatherstatus",class="note","Match 24 hourly rows to today's local forecast."),
 tags$a(href="https://open-meteo.com/",target="_blank","Weather by Open-Meteo"))
reset_inputs <- function(session) {
 updateCheckboxInput(session,"repair",value=TRUE)
 updateNumericInput(session,"limit",value=3)
 updateNumericInput(session,"lat",value=12.92)
 updateNumericInput(session,"lon",value=79.13)
}
extra_server <- function(input,output,session,data) {}
analyze <- function(d,input) {
  req(is.finite(input$limit),!is.null(input$repair))
  if(input$limit<1 || input$limit>10) stop("Use a threshold between 1 and 10.")
  live <- input$weather
  if(!is.null(live) && length(live$temps)==24 && identical(as.character(d$time),sprintf("%02d:00",0:23))){
    d$outdoor <- as.numeric(live$temps)
  } else live <- NULL
  med <- median(d$indoor,na.rm=TRUE)
  spread <- mad(d$indoor,na.rm=TRUE)
  flag <- is.na(d$indoor) | abs(d$indoor-med)>input$limit*spread
  d$status <- ifelse(is.na(d$indoor),"Missing",ifelse(flag,"Outlier","OK"))
  if(sum(!flag)<2) stop("At least two reliable indoor readings are needed.")
  d$clean <- d$indoor
  if(input$repair) d$clean <- approx(which(!flag),d$indoor[!flag],xout=seq_len(nrow(d)),rule=2)$y
  delta <- d$clean-d$outdoor
  if(!is.null(live)) d$forecast_date <- live$date
  list(top=metrics("Indoor mean"=paste0(fmt(mean(d$clean,na.rm=TRUE))," °C"),"Flagged"=sum(flag),"Mean gap"=if(any(is.finite(delta)))paste0(fmt(mean(delta,na.rm=TRUE))," °C") else "N/A"),
       title="Indoor and outdoor temperatures",graphic=chart(d$time,d$clean,d$outdoor,TRUE,TRUE),
       caption=paste("Teal shows indoor readings. Orange shows outdoor temperatures.",if(!is.null(live))paste("Open-Meteo forecast for",live$date) else "Using CSV values.", "The gap is indoor minus outdoor."),
       table_title="Sensor log",rows=d)
}


css <- r"---(body{margin:0;background:#f3f5f8;color:#17263e;font:15px/1.5 system-ui,sans-serif}
.container-fluid{padding:0}.wrap{max-width:1300px;padding:0 4%;margin:auto}
.mast{background:#102039;color:white}.top,.brand,.intro,.links,.rowhead,.foot{display:flex;align-items:center;justify-content:space-between;gap:12px}
.top{height:72px}.top a{color:white;font-size:14px}.brand{font-size:23px;font-weight:750;letter-spacing:-1px}
.logo{background:var(--accent);border-radius:10px;display:grid;place-items:center;width:39px;height:39px}
.intro{margin:30px 0 24px}h1{font-size:clamp(28px,3vw,42px);letter-spacing:-1.6px;font-weight:700;margin:0 0 7px}
p{margin:0;color:#52657b}h3{font-size:18px;letter-spacing:-.4px;font-weight:650;margin:0 0 16px}
.chip{background:white;border:1px solid #dae2eb;border-radius:40px;padding:7px 15px;font-size:13px;font-weight:600;max-width:230px;overflow-wrap:anywhere}
.chip:before{content:"";display:inline-block;border-radius:50%;width:9px;height:9px;background:var(--accent);margin-right:7px}
.layout{display:grid;grid-template-columns:263px minmax(0,1fr);gap:22px;align-items:start}
aside,.metric,.panel{background:white;border-radius:16px;padding:22px;border:1px solid #dfe5eb;box-shadow:0 2px 3px #152f5804}
.metrics{display:grid;grid-template-columns:repeat(3,1fr);gap:14px}.metric{padding:19px 20px}.metric span{font-size:14px;color:#516179;font-weight:500}
strong{display:block;font-size:clamp(22px,2.3vw,34px);font-weight:670;letter-spacing:-1px;overflow-wrap:anywhere}.metric:first-child{background:var(--accent);color:white}.metric:first-child span{color:white}
.panel{margin-top:17px}.panel:first-child{margin-top:0}.action,.btn{color:white;background:var(--accent);display:inline-block;font-size:14px;font-weight:600;border-radius:9px;padding:10px 15px;border:0;cursor:pointer;margin:0;text-align:center}
.action:hover,.action:focus,.btn:hover{color:white;filter:brightness(.9);text-decoration:none}
.upload{position:relative;width:100%;overflow:hidden}.upload input{position:absolute;inset:0;opacity:0;width:100%;cursor:pointer}.upload:focus-within{outline:3px solid #f80}
.links{margin:10px 0 14px}.links a{background:none;color:var(--accent);font-weight:600;padding:3px 0;font-size:14px}
.note,.notice,.foot{font-size:13px;color:#56697f;overflow-wrap:anywhere}.notice{border-top:1px solid #e2e8ef;padding-top:15px;margin-top:20px}
label{font-weight:550;font-size:14px}.form-control{border:1px solid #cfd8e2;border-radius:7px;box-shadow:none;height:38px}
svg text{font:14px system-ui;fill:#52657b}main svg{max-height:360px}.rowhead{margin-bottom:12px}.rowhead h3{margin:0}
.scroll{overflow:auto;margin:0 -8px 10px}table{width:100%;font-size:14px}td,th{padding:11px;border-bottom:1px solid #e9edf3;overflow-wrap:anywhere;min-width:82px}th{color:#516179;background:#f5f7fa;font-size:13px;text-transform:capitalize}.foot{padding:25px 0 35px}.help-block{font-size:13px}
@media(max-width:800px){.layout{grid-template-columns:minmax(0,1fr);gap:14px}.intro{display:block;margin:20px 0}.chip{display:inline-block;margin-top:10px}.metrics{gap:6px}.metric{padding:12px 8px}.metric span{font-size:12px}.metric strong{font-size:20px}.panel,aside{padding:16px}.foot{font-size:11px}.top{height:62px}svg text{font-size:20px}.panel svg{min-width:540px}.panel{overflow:auto}.brand{font-size:21px}.rowhead .action{white-space:nowrap}}
)---"
script <- r"---(document.addEventListener("change",async e=>{
 if(e.target.id!=="localcsv")return;
 const f=e.target.files[0];if(!f)return;
 e.target.value="";
 let msg;
 try{msg=f.size>1000000?{error:"File exceeds 1 MB."}:{name:f.name,text:await f.text()}}
 catch{msg={error:"Unable to read file."}}
 Shiny.setInputValue("upload",msg,{priority:"event"})
});

let epoch=0
function clearWeather(){
 epoch++
 Shiny.setInputValue("weather",null,{priority:"event"})
 document.getElementById('weatherstatus').textContent="Use rows 00:00 to 23:00 for a local forecast."
}
document.addEventListener("change",e=>{if(["localcsv","lat","lon"].includes(e.target.id))clearWeather()})
document.addEventListener("click",async e=>{
 if(e.target.id==="reset")clearWeather()
 if(e.target.id!=="forecast")return
 const id=++epoch, status=document.getElementById('weatherstatus')
 status.textContent="Requesting today's forecast…"
 try{
 let params=new URLSearchParams({latitude:document.getElementById("lat").value,longitude:document.getElementById("lon").value,hourly:"temperature_2m",forecast_days:1,timezone:"auto"})
 const r=await fetch("https://api.open-meteo.com/v1/forecast?"+params)
 if(!r.ok)throw Error()
 const {hourly}=await r.json()
 if(id!==epoch)return
 if(hourly.time.length!==24||!hourly.temperature_2m.every(Number.isFinite))throw Error()
 Shiny.setInputValue("weather",{date:hourly.time[0].slice(0,10),temps:hourly.temperature_2m},{priority:"event"})
 status.textContent="Forecast loaded. Applied only to 00:00 through 23:00 hourly rows."
 }catch{if(id===epoch){clearWeather();status.textContent="Forecast unavailable. Using CSV values."}}
})
)---"
ui <- fluidPage(
  tags$head(tags$title(brand), tags$style(HTML(paste0(":root{--accent:",accent,"}",css))),tags$script(HTML(script))),
  div(class="mast", div(class="wrap top",
    div(class="brand",span(class="logo",HTML('<svg viewBox="0 0 32 32" width="28" fill="none" stroke="white" stroke-width="3.5" stroke-linecap="round"><path d="M6 23V16M16 23V6M26 23V11"/></svg>')),brand),
    tags$a(href=paste0("https://github.com/rishika1099/",slug),target="_blank","Source code ↗"))),
  div(class="wrap",
    div(class="intro",div(h1(headline),p(subtitle)),uiOutput("source_label")),
    div(class="layout",
      tags$aside(
        h3("Data source"),
        tags$label(class="action upload", "Upload CSV",tags$input(id="localcsv",type="file",accept=".csv,text/csv")),
        div(class="links",report_link(example,"Sample CSV",paste0(brand,"-sample.csv")),actionLink("reset","Reset")),
        p(class="note",schema),
        tags$hr(),h3("Explore"),controls,
        div(class="notice","Files are processed in this session. Use up to 5,000 rows and 1 MB.")),
      tags$main(uiOutput("dashboard"))),
    div(class="foot", "Built with R and Shiny", span("Sample data is synthetic.")))
)
server <- function(input,output,session) {
  data <- reactiveVal(example)
  label <- reactiveVal("Sample data")
  problem <- reactiveVal("")
  observeEvent(input$upload,{
    tryCatch({
      if(!is.null(input$upload$error)) stop(input$upload$error)
      d <- parse_data(input$upload$text)
      data(d)
      label(input$upload$name)
      problem("")
    },error=function(e) problem(conditionMessage(e)))
  })
  observeEvent(input$reset,{
    data(example)
    label("Sample data")
    problem("")
    reset_inputs(session)
  })
  extra_server(input,output,session,data)
  output$source_label <- renderUI(div(class="chip",label()))
  output$dashboard <- renderUI({
    if(nzchar(problem())) return(panel("Check your file",p(problem()),p("Choose another CSV or reset to the sample.")))
    tryCatch({
      result <- analyze(data(),input)
      tagList(result$top,panel(result$title,result$graphic,p(class="note",result$caption)),
        div(class="panel",div(class="rowhead",h3(result$table_title),report_link(result$rows,"Export CSV",paste0(brand,"-report.csv"))),
          grid_table(result$rows),p(class="note",paste("Showing",min(12,nrow(result$rows)),"of",nrow(result$rows),"rows."))))
    },error=function(e) {
      if(inherits(e,"shiny.silent.error")) stop(e)
      panel("Adjust your selection",p(conditionMessage(e)))
    })
  })
}
shinyApp(ui,server)
