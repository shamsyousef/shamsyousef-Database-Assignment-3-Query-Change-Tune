# SQL Assignment Notes

\---

## Task 6 — Reading the Plan

### 1\. My Guess Before Running

* **Clustered Index Scan** on `finance.Invoices` to filter unpaid \& overdue rows.
* **Clustered Index Seek** on `identity.StudentProfiles` to fetch `StudentNumber`.
* **Nested Loops** or **Hash Match** for the `INNER JOIN`.
* **Compute Scalar** to calculate `Remaining` and `Urgency`.
* **Top N Sort** at the end to sort by `Remaining DESC` and take 15 rows.

### 2\. Measured Work \& Execution Time (`STATISTICS IO, TIME`)

```text
SQL Server parse and compile time:
   CPU time = 0 ms, elapsed time = 0 ms.

Table 'StudentProfiles'. Scan count 0, logical reads 333, physical reads 0, read-ahead reads 0.
Table 'Worktable'.       Scan count 0, logical reads 0,   physical reads 0, read-ahead reads 216.
Table 'Invoices'.        Scan count 9, logical reads 11007, physical reads 0, read-ahead reads 0.

SQL Server Execution Times:
   CPU time = 827 ms, elapsed time = 425 ms.
```

#### Explaining Every Number:

* **Parse and compile time (`0 ms`):** The execution plan was already cached in memory, so SQL Server didn't need to recompile it.
* **`Invoices` (`Scan count 9`, `logical reads 11,007`):**

  * **11,007 logical reads:** SQL Server read 11,007 data pages (\~86 MB) from memory (Buffer Pool) to scan the entire table.
  * **Scan count 9:** Indicates a parallel scan (8 worker threads + 1 coordinator thread).
  * **Physical reads = 0:** All pages were already cached in RAM, so no disk reads were needed for the table.
* **`StudentProfiles` (`Scan count 0`, `logical reads 333`):**

  * **Scan count 0:** Confirms a **Seek** (exact point lookup on the Primary Key) rather than a range scan.
  * **333 logical reads:** The `Nested Loops` executed the seek **111 times** × **3 pages** (B-Tree depth of the clustered index) = **333 logical reads**.
* **`Worktable` (`read-ahead reads 216`):**

  * A temporary internal table created in `tempdb` because the `Sort` operator ran out of granted memory and spilled to disk.
* **Execution Times (`CPU time = 827 ms`, `elapsed time = 425 ms`):**

  * **Elapsed time (425 ms):** Total wall-clock time the user waited.
  * **CPU time (827 ms):** Total work done across all CPU cores combined. Because `CPU time > elapsed time` (nearly 2x), this confirms the query ran **in parallel** across multiple cores.

### 3\. Actual Execution Plan Breakdown (Right to Left)

* **Clustered Index Scan (`\[Invoices].\[PK\_Invoices]`) — Cost: 64% | Time: 0.056s | Rows: 401,643 of 205,418 (195%)**

  * **What it does:** Scans every page of `finance.Invoices` and applies the `WHERE` filter (`PaidAmount < TotalAmount AND DueAtUtc < SYSUTCDATETIME()`).
  * **Why SQL Server chose it:** There is no nonclustered index on `DueAtUtc` / `PaidAmount` (SSMS flags a Missing Index with 52.8% impact).
  * **Estimation error:** Estimated 205,418 rows, but actually returned 401,643 rows (195% — nearly double).
* **Compute Scalar (1st) — Cost: 0%**

  * **What it does:** Evaluates `i.TotalAmount - i.PaidAmount AS Remaining` before the `Sort` so SQL Server has the values ready to sort by.
* **Sort (with Yellow Warning ⚠️) — Cost: 35% | Time: 0.316s | Rows: 111 of 15 (740%)**

  * **What it does:** Sorts the incoming rows by `Remaining DESC` per parallel thread (producing 111 rows across threads before the final `Top`).
  * **Why the warning:** Because SQL Server underestimated the row count (205k vs 401k), the memory grant was too small, forcing a **TempDB Spill** (which matches the `Worktable` 216 read-ahead reads).
* **Clustered Index Seek (`\[identity].\[StudentProfiles]`) — Parallel**

  * **What it does:** Fetches `StudentNumber` directly via the Primary Key (`sp.Id = i.StudentId`) only for the 111 rows coming out of the `Sort`.
* **Nested Loops (Inner Join) — Cost: 0% | Time: 0.317s | Rows: 111 of 15 (740%)**

  * **What it does:** For each of the 111 outer rows from `Sort`, probes `StudentProfiles` using the Index Seek.
  * **Why SQL Server chose it:** With only 111 outer rows and a Primary Key seek on the inner side, Nested Loops is the cheapest join operator.
* **Parallelism (Gather Streams) — Cost: 0% | Time: 0.322s | Rows: 15 of 15 (100%)**

  * **What it does:** Merges the parallel worker threads back into a single ordered stream.
* **Top — Cost: 0% | Time: 0.322s | Rows: 15 of 15 (100%)**

  * **What it does:** Takes the final top 15 rows from the merged stream and stops execution.
* **Compute Scalar (2nd) — Cost: 0%**

  * **What it does:** Evaluates the `CASE` expression (`Urgency`) **after** `Top (15)` so it only executes 15 times instead of 401,643 times.
* **SELECT — Cost: 0%**

  * Returns the final 15 rows to the client.

### 4\. Where My Guess Was Wrong

1. **Parallelism:** I did not expect `Parallelism (Gather Streams)` — SQL Server went parallel due to the large table scan cost.
2. **Sort Before Join:** I expected the `JOIN` to happen first and `Sort` at the end, but SQL Server sorted first so the `Nested Loops` + `Index Seek` only ran 111 times (333 logical reads) instead of 401,643 times.
3. **Split `Compute Scalar`:** SQL Server split the calculations into two operators — `Remaining` before `Sort`, and `Urgency` delayed until after `Top (15)`.
4. **TempDB Spill Warning:** I did not expect the yellow warning on `Sort`, which was caused by the 195% row underestimation.

\---

## Task 7 — Make It Faster (SARGability)

All slow queries below were **Non-SARGable** (wrapping or transforming an indexed column in `WHERE`, preventing SQL Server from using an **Index Seek** and forcing an **Index Scan**):

|#|Problem (Before)|Fix (After)|Plan Change|
|-|-|-|-|
|**7.1**|`YEAR(CreatedAtUtc)` and `MONTH(CreatedAtUtc)` wrapped the column.|Replaced with a date range: `CreatedAtUtc >= '2026-03-01' AND CreatedAtUtc < '2026-04-01'`.|Index Scan → **Index Seek** (`IX\_Users\_CreatedAtUtc`)|
|**7.2**|`DATEDIFF(DAY, PaidAtUtc, ...)` wrapped `PaidAtUtc`.|Moved calculation to the right side: `PaidAtUtc >= DATEADD(DAY, -30, CAST(SYSUTCDATETIME() AS DATE))`.|Index Scan → **Index Seek** (`IX\_Payments\_PaidAtUtc`)|
|**7.3**|`LEFT(LastName, 3) = N'Abd'` wrapped `LastName`.|Replaced with prefix pattern: `LastName LIKE N'Abd%'`.|Index Scan → **Index Seek** (`IX\_Users\_LastName`)|
|**7.4**|Arithmetic on column: `Id + 1 = 50001`.|Simplified constant: `Id = 50000`.|Clustered Index Scan → **Clustered Index Seek**|
|**7.5**|`InvoiceNumber` (`VARCHAR`) compared to `N'...'` (`NVARCHAR`) caused **Implicit Conversion** warning.|Removed `N` prefix (`'LAB-INV-2026-000001'`) to match `VARCHAR`.|Index Scan + Warning → **Index Seek** (`IX\_Invoices\_Number`)|
|**7.6**|`UPPER(Email) = UPPER(@Email)` wrapped `Email` unnecessarily (DB collation is Case-Insensitive).|Removed `UPPER()` → `Email = @Email`.|Index Scan → **Index Seek** (`IX\_Users\_Email`)|
|**7.7**|Catch-all predicate `(@LastName IS NULL OR LastName = @LastName)` forced one cached Scan plan for all values.|Added `OPTION (RECOMPILE)` so SQL Server builds a Seek plan for the actual runtime value.|Index Scan → **Index Seek** (`IX\_Users\_LastName`)|
|**7.8**|Custom example: `WHERE ISNULL(LastName, N'') = N'Hassan'` wrapped `LastName` in `ISNULL()`.|Rewrote as `WHERE LastName = N'Hassan'`.|Index Scan → **Index Seek** (`IX\_Users\_LastName`)|

\---

## Task 8 — When the Estimate Is Wrong (TempDB Spill)

* **What happened:** The `Sort` operator displayed a yellow warning: *Operator used tempdb to spill data during execution with spill level 1*.
* **Why it happened:** SQL Server severely underestimated the number of rows entering the `Sort` (due to stale statistics or unknown local variable values). Because the **Memory Grant** is calculated from the row estimate, SQL Server allocated far less RAM than needed. When the actual 150,010 rows arrived, the sort ran out of memory and spilled to `tempdb`.
* **What Spill Level means:**

  * **Spill Level 1:** Data was written to and read back from `tempdb` in a single pass.
  * **Spill Level 2+:** Data was too large even for a single disk pass and required multiple read/write passes to `tempdb`, multiplying the performance hit.
* **Why it is slow:** Disk I/O in `tempdb` is orders of magnitude slower than in-memory sorting, and it creates contention on `tempdb` for other queries on the server.
* **The Fix:** Updated statistics (`UPDATE STATISTICS ... WITH FULLSCAN`) / used `OPTION (RECOMPILE)` so the optimizer sees the true row count, allocates an accurate Memory Grant up front, and completes the sort entirely in RAM with **no warning**.

\---

## Task 9 — One of Each (`DISTINCT`)

1. **`DISTINCT` on an unindexed column (`Category`):**

   * **Operator used:** **`Hash Match (Aggregate)`**.
   * **How it works:** Builds an in-memory hash table, hashes each row's `Category`, and outputs only the first occurrence of each distinct value. It works on unsorted data, but requires a memory grant (and can spill to `tempdb`).
2. **The cheaper operator SQL Server did NOT use:**

   * **Operator:** **`Stream Aggregate`**.
   * **How it works:** Reads rows sequentially and compares each row only to the immediately preceding row, emitting a row whenever the value changes. It uses almost zero memory.
   * **What the data needs:** The input **must already be sorted** by `Category` (e.g., via a **Nonclustered Index on `Category`**). Without an index, SQL Server would have to add an expensive `Sort` operator first, so it chose `Hash Match` instead.
3. **`DISTINCT` on an already unique column (`Id` — Primary Key):**

   * **Plan:** Only a **`Clustered Index Scan`** — no `Hash Match` and no `Stream Aggregate`.
   * **Why:** Because `Id` has a `PRIMARY KEY` (unique) constraint, the query optimizer guarantees every value is already unique and completely eliminates the `DISTINCT` operator.

\---

## Task 10 — The CTO's Question (`INT`/`BIGINT` vs `GUID`)

|Criteria|Numbers (`INT` / `BIGINT IDENTITY`)|GUIDs (`UNIQUEIDENTIFIER`)|
|-|-|-|
|**Storage Size**|Small: **4 bytes** (`INT`) or **8 bytes** (`BIGINT`).|Large: **16 bytes** (2x–4x larger; also bloats every nonclustered index that includes the clustering key).|
|**Insert Performance \& Fragmentation**|**Fast \& sequential:** New rows append to the end of the Clustered Index → minimal page splits.|**Slow if random (`NEWID()`):** Causes heavy page splits and index fragmentation (mitigated by `NEWSEQUENTIALID()` or UUIDv7).|
|**Distributed / Offline Generation**|**Hard:** Requires a central database/sequence to avoid ID collisions.|**Easy:** Clients, microservices, or offline apps can generate globally unique IDs independently before hitting the DB.|
|**Security / Predictability**|**Predictable:** Easy to guess adjacent IDs (`/invoices/1001`) and infer business volume.|**Unpredictable:** Hard to enumerate or guess in public URLs/APIs.|

* **When to use Numbers (`INT`/`BIGINT`):** Default choice for internal Primary Keys, Clustered Indexes, high-volume transactional tables, and join-heavy relational schemas where storage and write performance matter most.
* **When to use GUIDs (`UNIQUEIDENTIFIER`):** Distributed systems/microservices, offline-first mobile apps, merging data from multiple databases without collisions, or public-facing external IDs (often stored as a separate `UNIQUE` column while keeping `BIGINT` as the internal Clustered PK).

