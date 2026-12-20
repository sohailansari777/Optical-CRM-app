# Dynamic Lens Customization & Column Schema

## Overview
OptiManager provides an Excel-like dynamic lens spreadsheet grid. Rather than fixing `SPH`, `CYL`, `ADD`, `Stock` as hardcoded schema properties, sections and columns are dynamically defined.

## Schema
- **LensSection**: Represents a Box or Category (e.g. `Box 1: Blue Block Blue`, `Box 2: Progressive Lenses`).
- **LensColumn**:
  - `columnId`: Unique column identifier preserving data integrity across renames.
  - `name`: Visible title in table header (e.g. `Index No`, `SPH`, `Coating`).
  - `type`: `text`, `number`, `decimal`, `currency`, `date`, `dropdown`, `checkbox`, `stock`.
  - `isStockLinked`: Links stock quantity directly to inventory deduction on sales.
- **LensRow**: Contains a map of `cells` (`columnId -> String value`).

## Actions Supported
1. Create new Lens Box/Section
2. Add Custom Column (choose data type)
3. Rename Column
4. Add Row / Delete Row
5. Inline Cell Editing
