// Importes y Dependencias
import { createClient } from '@supabase/supabase-js'

const supabaseUrl = import.meta.env.VITE_SUPABASE_URL
const supabaseKey = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY

// Verificamos que las variables de entorno estén definidas
if (!supabaseUrl || !supabaseKey) {
  throw new Error('Las variables de entorno VITE_SUPABASE_URL o VITE_SUPABASE_PUBLISHABLE_KEY no están definidas')
}

// Creamos el cliente de Supabase
export const supabase = createClient(supabaseUrl, supabaseKey)