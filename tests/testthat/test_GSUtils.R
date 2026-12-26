# test_GSUtils.R
# Author: Emmanuel Blondel <emmanuel.blondel1@gmail.com>
#
# Description: Unit tests for GSUtils.R
#=======================
require(geosapi, quietly = TRUE)
require(testthat)

context("GSUtils")

make_mock_response <- function(url, status_code, content_type, body) {
  headers <- list("content-type" = content_type)
  class(headers) <- c("insensitive", "list")
  structure(
    list(
      url = url,
      status_code = as.integer(status_code),
      headers = headers,
      content = charToRaw(enc2utf8(body))
    ),
    class = "response"
  )
}

test_that("GSUtils$GET sets Accept header for XML and JSON requests", {
  captured_headers <- list()
  testthat::local_mocked_bindings(
    GET = function(url = NULL, config = list(), ..., handle = NULL) {
      captured_headers[[length(captured_headers) + 1L]] <<- config$headers
      make_mock_response(url, 200L, "application/xml", "<ok/>")
    },
    .package = "httr"
  )

  GSUtils$GET("http://localhost:8080/geoserver/rest", "admin", "geoserver", "/layers/test.xml")
  GSUtils$GET("http://localhost:8080/geoserver/rest", "admin", "geoserver", "/about/system-status", contentType = "application/json")
  GSUtils$GET("http://localhost:8080/geoserver/rest", "admin", "geoserver", "/workspaces.xml", contentType = FALSE)
  capture.output(
    GSUtils$GET("http://localhost:8080/geoserver/rest", "admin", "geoserver", "/about/system-status", contentType = "application/json", verbose = TRUE)
  )

  expect_equal(unname(captured_headers[[1]][["Accept"]]), "text/xml, application/xml, */*")
  expect_false("Content-Type" %in% names(captured_headers[[1]]))
  expect_equal(unname(captured_headers[[2]][["Accept"]]), "application/json")
  expect_equal(unname(captured_headers[[3]][["Accept"]]), "text/xml, application/xml, */*")
  expect_equal(unname(captured_headers[[4]][["Accept"]]), "application/json")
})

test_that("GSUtils$parseResponseXML rejects non-XML payloads clearly", {
  json_req <- make_mock_response(
    "http://localhost:8080/geoserver/rest/layers/myLayerName.xml",
    200L,
    "application/json",
    '{"layer":{"name":"myLayerName","type":"VECTOR"}}'
  )
  expect_error(
    GSUtils$parseResponseXML(json_req),
    "Expected XML response from GeoServer"
  )
})

test_that("GET-based manager operations negotiate XML instead of JSON (#79)", {
  captured_accepts <- character()
  testthat::local_mocked_bindings(
    GET = function(url = NULL, config = list(), ..., handle = NULL) {
      accept <- if (!is.null(config$headers) && "Accept" %in% names(config$headers)) {
        unname(config$headers[["Accept"]])
      } else {
        "application/json, text/xml, application/xml, */*"
      }
      if (grepl("/web$", url)) {
        return(make_mock_response(url, 200L, "text/html", "<html><body><strong>2.28.0</strong></body></html>"))
      }
      captured_accepts <<- c(captured_accepts, accept)
      if (grepl("/geoserver/rest$", url)) {
        return(make_mock_response(url, 200L, "text/html", "<html><body>GeoServer REST</body></html>"))
      }

      json_pos <- regexpr("application/json", accept, fixed = TRUE)
      xml_pos <- regexpr("xml", accept, fixed = TRUE)
      wants_json <- (json_pos > 0L) && (xml_pos < 0L || json_pos < xml_pos)
      if (grepl("/layers/myLayerName\\.xml$", url)) {
        if (wants_json) {
          return(make_mock_response(url, 200L, "application/json", '{"layer":{"name":"myLayerName","type":"VECTOR"}}'))
        }
        return(make_mock_response(
          url, 200L, "application/xml",
          "<layer><name>myLayerName</name><type>VECTOR</type><defaultStyle><name>MyStyle</name></defaultStyle><enabled>true</enabled><queryable>true</queryable><advertised>true</advertised></layer>"
        ))
      }
      if (grepl("/featuretypes\\.xml\\?list=", url)) {
        if (wants_json) {
          return(make_mock_response(url, 200L, "application/json", '{"featureTypes":{"featureType":[{"name":"myLayerName"}]}}'))
        }
        return(make_mock_response(
          url, 200L, "application/xml",
          "<featureTypes><featureType><name>myLayerName</name></featureType></featureTypes>"
        ))
      }
      if (grepl("/featuretypes/myLayerName\\.xml$", url)) {
        if (wants_json) {
          return(make_mock_response(url, 200L, "application/json", '{"featureType":{"name":"myLayerName"}}'))
        }
        return(make_mock_response(
          url, 200L, "application/xml",
          "<featureType><name>myLayerName</name><nativeName>myLayerName</nativeName><srs>EPSG:4326</srs><nativeCRS>EPSG:4326</nativeCRS><latLonBoundingBox><minx>-180</minx><maxx>180</maxx><miny>-90</miny><maxy>90</maxy><crs>EPSG:4326</crs></latLonBoundingBox><nativeBoundingBox><minx>-180</minx><maxx>180</maxx><miny>-90</miny><maxy>90</maxy><crs>EPSG:4326</crs></nativeBoundingBox><enabled>true</enabled></featureType>"
        ))
      }
      if (grepl("/workspaces\\.xml$", url)) {
        if (wants_json) {
          return(make_mock_response(url, 200L, "application/json", '{"workspaces":{"workspace":[{"name":"myWorkspace"}]}}'))
        }
        return(make_mock_response(url, 200L, "application/xml", "<workspaces><workspace><name>myWorkspace</name></workspace></workspaces>"))
      }
      if (grepl("/namespaces\\.xml$", url)) {
        if (wants_json) {
          return(make_mock_response(url, 200L, "application/json", '{"namespaces":{"namespace":[{"name":"myWorkspace"}]}}'))
        }
        return(make_mock_response(url, 200L, "application/xml", "<namespaces><namespace><name>myWorkspace</name></namespace></namespaces>"))
      }
      if (grepl("/styles\\.xml$", url)) {
        if (wants_json) {
          return(make_mock_response(url, 200L, "application/json", '{"styles":{"style":[{"name":"MyStyle"}]}}'))
        }
        return(make_mock_response(url, 200L, "application/xml", "<styles><style><name>MyStyle</name></style></styles>"))
      }
      make_mock_response(url, 404L, "text/plain", "Not found")
    },
    DELETE = function(url = NULL, config = list(), ..., handle = NULL) {
      make_mock_response(url, 200L, "text/plain", "")
    },
    .package = "httr"
  )

  gsman <- GSManager$new("http://localhost:8080/geoserver", "admin", "geoserver")

  lyr <- gsman$getLayer("myLayerName")
  expect_is(lyr, "GSLayer")
  expect_equal(lyr$name, "myLayerName")

  fts <- gsman$getFeatureTypes("myWorkspace", "myDatastore")
  expect_equal(length(fts), 1L)
  expect_is(fts[[1]], "GSFeatureType")
  expect_equal(fts[[1]]$name, "myLayerName")

  ft <- gsman$getFeatureType("myWorkspace", "myDatastore", "myLayerName")
  expect_is(ft, "GSFeatureType")
  expect_equal(ft$name, "myLayerName")

  expect_true(gsman$unpublishLayer("myWorkspace", "myDatastore", "myLayerName"))
  expect_equal(length(gsman$getWorkspaces()), 1L)
  expect_equal(length(gsman$getNamespaces()), 1L)
  expect_equal(length(gsman$getStyles()), 1L)
  expect_true(all(captured_accepts == "text/xml, application/xml, */*"))
})
