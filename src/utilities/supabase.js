// Imports and Dependencies
import { createClient } from '@supabase/supabase-js'

// const supabaseUrl = import.meta.env.VITE_SUPABASE_URL
// const supabaseKey = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY

const testSupabaseUrl = '';
const testSupabaseKey = '';
export const supabase = createClient(testSupabaseUrl, testSupabaseKey);

// --------------------------------------------------
// Utility functions for 'usuarios' table in Supabase
// --------------------------------------------------

// Function to log in the user  

// Function to sign out the user  

// Function to return the current session data for the logged-in user

// Function to return all data of every user for the 'administrador' user 

// Function for the administrador to create a new user

// Function for the administrador to delete a user

// Function for the administrador to update a user's information

// ----------------------------------------------------
// Utility functions for 'calendario' table in Supabase
// ----------------------------------------------------

// Function to get the calendar for a specific date or range of dates

// Function for every user to view the calendar

// Function for 'administrador' user to modify the calendar

// ------------------------------------------------
// Utility functions for 'clases' table in Supabase
// ------------------------------------------------

// Function for every user to view all the available classes

// Function for the logged-in user to enroll in a class

// Function for the logged-in user to unenroll from a class

// Function for the logged-in user to view their enrolled classes

// Function for an 'administrador' user to create classes

// Function for an 'administrador' user to update classes

// Function for an 'administrador' user to delete classes

// ----------------------------------------------------
// Utility functions for 'asistencia' table in Supabase
// ----------------------------------------------------

// Function for every user to view their own attendance records

// Function for the logged-in user to mark their attendance

// Function for a 'profesor' or 'ayudante_profesor' to update the state of an attendance record

// Function for a 'profesor' or 'ayudante_profesor' to view attendance records for their classes

// Function for a 'profesor' or 'ayudante_profesor' to give comments or 'observaciones' on attendance records

// Function for an 'administrador' to get an attendance report 

// Function for an 'administrador' to validate attendance records

// Function for an 'administrador' to invalidate attendance records
