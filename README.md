# Benchmarking Go vs Python for Building High-Throughput MSSQL to Parquet Pipeline in AWS Glue

## 1. Problem Statement

I am ingesting large MSSQL tables (5M+ rows, 30+ columns) into Parquet using AWS Glue. Python is the standard ETL language on Glue, but the question is if it's fast enough for the data path?

## 2. Language and Architecture Decision

Python has rich Glue SDK and easy to maintain. It's also the existing language for 100+ pipelines running in my production environment.
On the other hand, I know that Go can handle the MSSQl->Arrow->Parquet data path.

Thus, my idea is to use Python to ONLY orchestrate the Go process, i.e. it executes the Go binary, passes the config JSON and reads the summary, while the data path will be fully running in Go process.

## 2.1 Why Go and not Rust?

I have also tinkered with Rust for a while and Rust has better integration with Python using the PyO3 SDK. However, the main constraint in this case is the target environment in my production setup uses NTLM (Windows domain) authentication against MSSQL. This constraint eliminated several options:

- **Rust (`tiberius`)**: No NTLM support on Linux. Tiberius relies on the Windows SSPI API for Windows auth, which as of the time of the writing, does not exist on Linux [https://github.com/saurabh500/mssql-tiberius-bridge/issues/66]. It would need a separate NTLM implementation or Kerberos setup which neither is practical for Glue.

- **Go (`go-mssqldb`)**: Pure Go NTLM implementation built into the driver. Works on Linux out of the box with zero system dependencies. It produces single static binary and thus, trivial to deploy on Glue.

- **Python (`pymssql`/FreeTDS)**: FreeTDS handles NTLM natively on Linux. It already works (current pipelines are using this).

- **ConnectorX**: It uses Tiberius under the hood thus it also does not support NTLM on Linux.

- **turbodbc**: Turbodbc requires ODBC drivers that can't be easily installed on Glue's environment.

Go was the only compiled language with production-ready NTLM on Linux + Arrow/Parquet libraries + easy deployment i.e. single binary with no runtime dependencies. Hence, the benchmark explained here is Go vs Python, the only two viable options for AWS Glue environment.

The hypotheses here is Go will be faster than Python to ingest the same amount of data from MSSQL.

## 3. Why Go is Faster

### 3.1 TDS Data Parsing

Tabular Data Stream (TDS) is an application layer protocol used to transfer data between a database server and a client which originally developed by Sybase for their Sybase SQL Server and eventually used by Microsoft after their purchase of the license for the source code which eventually evolved into Microsoft SQL Server. FreeTDS is a free soruce code library which is a re-implementation of the TDS protocol. The API allows applications written in languages such as Python, C, Go, or Java to connect to the MS-SQL server.

Both `go-mssqldb` and `pymssql` (which wraps FreeTDS) parse the same TDS wire protocol with some differences:

- **Go (`go-mssqldb`)**: Pure Go implementation. It has no FFI boundary i.e. no C <-> Python type marshalling. When parsing TDS value to Arrow, each row is decoded directly into typed Go values (`int64`, `string`, `[]byte`) and appended to pre-allocated, growable byte slices (no expensive malloc operations). As for the I/O, the Go runtime's goroutine scheduler handles I/O multiplexing well i.e. when one goroutine blocks on a network read, others continue processing. This promises out-of-the-box faster throughput.

- **Python (`pymssql` with FreeTDS)**: FreeTDS is a C library which parses TDS packets which then cross the C -> Python boundary via CPython extension API. Each cell becomes a Python object (heap-allocated, reference-counted). For 1M x 33 columns = 33M cells, that's 33M Python object allocations + reference count increments just to receive the data.

Theoretical Advantage of Go vs Python: ~2-3x due to Python's object allocation + C->Python boundary crossing.

### 3.2 Arrow Column Building

- **Go (arrow-go)**: Arrow builders are typed arrays backed by contiguous byte buffers. Appending an `int64` is a single write to a pre-allocated buffer i.e. no allocation per value. In the later part of the test, we use a pre-computed append closures and it means there's zero type dispatch per cell. It looks something like this:

```go
// Hot loop - one closure call per cell, no type switch
for i, val := range values {
    appenders[i](val) // closure already knows that it's an Int32Builder, just cast and append
}
```

The closure captures a concrete `*array.Int32Builder` pointer at setup time. The compiler can inline the append path. CPU branch predictor sees a single code path per column.

- **Python (pyarrow)**: We use `pa.array(values, type=field.type)` to process a Python list of Python objects. For each element: check type, unbox Python int/str/None to C value, validate, append to Arrow buffer. The list itself is 33M Python object pointers that must be traversed. Even with batch construction (`pa.array` over a list), the per-element unboxing cost remains.

Theoretical advantage of Go against Python: ~2-3x due to Python's object unboxing + list traversal.
