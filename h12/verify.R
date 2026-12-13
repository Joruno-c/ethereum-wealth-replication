# Compare all result cells with the Word table exports after computing and saving
# every result. Ignore display punctuation in counts, whitespace and case.
norm <- function(x) tolower(gsub("[[:space:],]", "", x))
audit <- stack(lapply(table_ids, function(id) {
  name <- paste0("table_", id)
  ref <- read.csv(file.path("reference", paste0(name, ".csv")), colClasses = "character",
                  check.names = FALSE, na.strings = character(0), encoding = "UTF-8")
  actual <- get(name)
  stopifnot(identical(dim(ref), dim(actual)))
  start <- if (id %in% c("A3", "A4", "A5", "A6")) 3 else 2
  stack(lapply(start:ncol(ref), function(j) {
    data.frame(table = id, row = seq_len(nrow(ref)), column = names(actual)[j],
               expected = gsub("[[:space:]]+", " ", ref[[j]]), computed = actual[[j]],
               match = norm(ref[[j]]) == norm(actual[[j]]))
  }))
}))
save_csv(audit, "verification")
checked <- audit$expected != ""
message(sprintf("H1/H2: %d/%d nonempty result cells matched across %d tables.",
                sum(audit$match & checked), sum(checked), length(table_ids)))
if (!all(audit$match)) {
  print(audit[!audit$match, ])
  stop("H1/H2 verification failed. See ", file.path(output, "verification.csv"))
}
