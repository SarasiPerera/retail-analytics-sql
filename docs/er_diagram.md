# Entity-Relationship Diagram

View rendered: paste the block below into the [Mermaid Live Editor](https://mermaid.live)
or view directly on GitHub (GitHub renders Mermaid code blocks natively in `.md` files).

```mermaid
erDiagram
  CATEGORIES ||--o{ PRODUCTS : groups
  SUPPLIERS ||--o{ PRODUCTS : supplies
  STORES ||--o{ EMPLOYEES : employs
  STORES ||--o{ ORDERS : hosts
  STORES ||--o{ INVENTORY : stocks
  CUSTOMERS ||--o{ ORDERS : places
  EMPLOYEES ||--o{ ORDERS : processes
  ORDERS ||--o{ ORDER_ITEMS : contains
  ORDERS ||--o{ PAYMENTS : paid_by
  PRODUCTS ||--o{ ORDER_ITEMS : appears_in
  PRODUCTS ||--o{ INVENTORY : tracked_in

  CATEGORIES {
    int category_id PK
    string category_name
  }
  SUPPLIERS {
    int supplier_id PK
    string supplier_name
    string contact_email
    string city
    string country
  }
  PRODUCTS {
    int product_id PK
    string product_name
    int category_id FK
    int supplier_id FK
    numeric unit_price
    numeric cost_price
  }
  STORES {
    int store_id PK
    string store_name
    string city
    string region
    date opened_date
  }
  EMPLOYEES {
    int employee_id PK
    string first_name
    string last_name
    string email
    string role
    int store_id FK
    date hire_date
  }
  CUSTOMERS {
    int customer_id PK
    string first_name
    string last_name
    string email
    date signup_date
    string city
    string region
  }
  ORDERS {
    int order_id PK
    int customer_id FK
    int store_id FK
    int employee_id FK
    date order_date
    string order_status
  }
  ORDER_ITEMS {
    int order_item_id PK
    int order_id FK
    int product_id FK
    int quantity
    numeric unit_price
    numeric discount_pct
  }
  PAYMENTS {
    int payment_id PK
    int order_id FK
    string payment_method
    numeric amount
    date payment_date
    string payment_status
  }
  INVENTORY {
    int inventory_id PK
    int product_id FK
    int store_id FK
    int quantity_in_stock
    int reorder_threshold
    date last_restocked_date
  }
```
