export interface Project {
  id: string
  project_code: string
  name_th: string
  name_en: string | null
  property_type_id: string
  building_registration_date: string | null
  address: string | null
  is_active: boolean
  created_at: string
  updated_at: string
  property_types?: { name_th: string; name_en: string }
}

export interface Unit {
  id: string
  project_id: string
  unit_number: string
  house_number: string | null
  sale_type: 'sena' | 'livnex' | 'rentnex'
  warranty_version_id: string
  transfer_date: string | null
  move_in_date: string | null
  lease_start_date: string | null
  lease_end_date: string | null
  owner_name: string | null
  owner_contact: string | null
  notes: string | null
  is_active: boolean
  created_at: string
  updated_at: string
  projects?: { project_code: string; name_th: string }
  warranty_versions?: { version_code: string }
}

export interface PropertyType {
  id: string
  name_th: string
  name_en: string
  is_active?: boolean
}

export interface WarrantyVersion {
  id: string
  version_code: string
  effective_date: string | null
  notes: string | null
  status?: string
  name?: string | null
  description?: string | null
}

export interface WarrantyStatus {
  unit_id: string
  project_code: string
  project_name: string
  unit_number: string
  house_number: string | null
  sale_type: string
  brand: string
  property_type: string
  warranty_type: string
  base_date: string | null
  expiry_date: string
  effective_expiry: string
  warranty_status: 'active' | 'expired'
  days_remaining: number
  owner_name: string | null
  owner_contact: string | null
  transfer_date: string | null
  move_in_date: string | null
  lease_start_date: string | null
  base_date_type?: string | null
  base_date_type_en?: string | null
}

// ── Master Data Types ──

export interface Product {
  id: string
  name_th: string
  name_en: string | null
  unit_warranty_type_codes: string[]
  common_warranty_type_codes: string[]
  is_active: boolean
  created_at: string
  updated_at: string
}

export interface AssetScope {
  id: string
  name_en: string
  name_th: string
  created_at: string
}

export interface WarrantyType {
  id: string
  code: string
  name_th: string
  name_en: string | null
  in_unit: boolean
  in_common_area: boolean
  is_active: boolean
  created_at: string
  updated_at: string
}

export interface BaseDateType {
  id: string
  name_en: string
  name_th: string
  description: string | null
  created_at: string
}

export interface RepairItem {
  id: string
  name_th: string
  asset_scope_id: string | null
  warranty_version_id: string | null
  warranty_type_id: string | null
  is_active: boolean
  created_at: string
  updated_at: string
  asset_scopes?: { name_en: string; name_th: string }
  warranty_versions?: { version_code: string }
  warranty_types?: { code: string; name_th: string }
}

export interface WarrantyExtension {
  id: string
  unit_id: string
  warranty_type_id: string | null
  extension_type: string
  original_expiry_date: string
  new_expiry_date: string | null
  reason: string
  status: 'pending' | 'approved' | 'rejected' | 'expired'
  approved_by: string | null
  approved_at: string | null
  notes: string | null
  created_at: string
  updated_at: string
  warranty_types?: { name_th: string; code: string }
  units?: { unit_number: string; projects?: { project_code: string; name_th: string } }
}

export interface AuditLog {
  id: string
  table_name: string
  record_id: string
  action: string
  old_data: Record<string, unknown> | null
  new_data: Record<string, unknown> | null
  changed_by: string | null
  changed_at: string
}
