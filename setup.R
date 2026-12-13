# Network access is limited to --setup.
pkgs <- c("haven", "sandwich")
missing <- pkgs[!vapply(pkgs, requireNamespace, logical(1L), quietly = TRUE)]
if (length(missing) && "--setup" %in% commandArgs(trailingOnly = TRUE)) {
  dir.create(".r-library", showWarnings = FALSE)
  .libPaths(c(normalizePath(".r-library"), .libPaths()))
  install.packages(missing, lib = .libPaths()[1], repos = "https://cloud.r-project.org")
}
for (pkg in pkgs) {
  if (!requireNamespace(pkg, quietly = TRUE))
    stop("Missing R package ", pkg, ". Run python reproduce.py --setup with internet access.")
}
# Record the time-series dependency used by sandwich alongside the direct packages.
record <- c(pkgs, "zoo")
versions <- c(R.version.string, paste(record, vapply(record, function(p) as.character(packageVersion(p)), "")))
writeLines(versions, "outputs/R-versions.txt")
print(versions)
