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
versions <- c(R.version.string, paste(pkgs, vapply(pkgs, function(p) as.character(packageVersion(p)), "")))
writeLines(versions, "outputs/R-versions.txt")
print(versions)

