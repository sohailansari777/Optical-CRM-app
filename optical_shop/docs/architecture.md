# OptiManager — Architecture & Technical Specifications

## 1. Project Overview
OptiManager is a modern Optical Shop Management & CRM application built with **Flutter**, **Riverpod**, and **Material 3**.

## 2. Directory Structure
```
lib/
├── app/                  # App shell layout & main configuration
├── core/
│   ├── constants/        # System colors, typography presets
│   ├── theme/            # Centralized Material 3 dark optical theme
│   └── utils/            # Helper utilities
├── data/
│   ├── models/           # Multi-tenant data models (shopId)
│   └── datasources/      # Mock database seed & state
├── features/
│   ├── dashboard/        # KPI cards & fl_chart revenue graphs
│   ├── customers/        # Customer CRM & Optical prescriptions (OD/OS)
│   ├── lenses/           # Dynamic Excel-like customizable spreadsheet grid
│   ├── frames/           # Frame SKU catalog & low-stock alerts
│   ├── pos_sales/        # POS Order creation & 4-step wizard
│   ├── invoices/         # PDF Invoice rendering, printing & sharing
│   ├── marketing/        # WhatsApp marketing campaign manager
│   ├── reports/          # Financial revenue breakdown & net revenue
│   ├── staff/            # Role-based access control (Owner, Manager, Staff)
│   └── settings/         # Shop profile & invoice settings
├── providers/            # Riverpod state provider (appStateProvider)
├── services/             # PDF Service generator (PdfService)
├── widgets/              # Reusable UI components (Sidebar, TopHeader, Badges)
└── main.dart
```

## 3. Core Technical Pillars
1. **Multi-Tenant Ready (`shopId`)**: Every model includes `shopId` for SaaS multi-shop readiness.
2. **Dynamic Excel-Style Lens Grid**: `LensSectionModel` -> `LensColumnModel` -> `LensRowModel` with dynamic data types (Text, Number, Dropdown, Currency, Stock).
3. **Role-Based Access Control**: Configurable roles (`Owner`, `Manager`, `Staff`) restricting feature navigation.
4. **PDF Invoice Engine**: Automated PDF invoice generation with shop branding, OD/OS prescription table, itemized pricing, and print/download capabilities.
