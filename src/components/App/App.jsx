// Importes y Dependencias
import { useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import { supabase } from '../../lib/supabaseClient';

// Contante de tiempo antes de cierre de sesión automático por inactividad
const AUTO_LOGOUT_TIME = 10 * 60 * 1000; // 10 minutos en milisegundos

// Constante donde se guarda la marca del tiempo de la última actividad del usuario
const LAST_ACTIVITY_STORAGE = 'last_user_activity';

const App = () => {
  const navigate = useNavigate();
  
  // Usamos un Effect para manejar el cierre de sesión automático por inactividad
  useEffect(() => {
    let ultimaEstampa = 0;

    // Función para registrar la actividad del usuario en el almacenamiento local
    const registrarActividad = () => {
      const ahora = Date.now();
      // Cada 2 segundos se actualiza la marca de la última actividad
      if (ahora - ultimaEstampa > 2000) {
        ultimaEstampa = ahora;
        localStorage.setItem(LAST_ACTIVITY_STORAGE, ahora.toString());
      }
    };

    // Función para comprobar la inactividad del usuario y cerrar sesión si es necesario
    const comprobarInactividad = async () => {
      const ultimaActividad = parseInt(localStorage.getItem(LAST_ACTIVITY_STORAGE) || '0', 10);

      if (!ultimaActividad) {
        registrarActividad();
        return;
      }

      if (Date.now() - ultimaActividad > AUTO_LOGOUT_TIME) {
        localStorage.removeItem(LAST_ACTIVITY_STORAGE);

        const { data: { user } } = await supabase.auth.getUser();
        if (user) {
          await supabase.auth.signOut();
          navigate('/login');
        }
      }
    };

    // Array de eventos que indican actividad del usuario y que deben reiniciar el temporizador de inactividad
    const eventosActividad = ['mousedown', 'mousemove', 'keydown', 'scroll', 'touchstart'];
    eventosActividad.forEach(evento => document.addEventListener(evento, registrarActividad));

    // Escuchamos cambios en el almacenamiento local para detectar cierre de sesión desde otra pestaña
    window.addEventListener('storage', (e) => {
      if (e.key === LAST_ACTIVITY_STORAGE && e.newValue === null) {
        navigate('/login');
      }
    });

    // Comprobamos la inactividad del usuario al montar el componente y establecemos un intervalo para seguir comprobándola periódicamente
    comprobarInactividad();
    const intervalo = setInterval(comprobarInactividad, 2000);

    // Limpiamos los recursos cuando el componente se desmonta: eliminamos los listeners y el intervalo de comprobación de inactividad
    return () => {
      eventosActividad.forEach(evento => document.removeEventListener(evento, registrarActividad));
      window.removeEventListener('storage', (e) => {
        if (e.key === LAST_ACTIVITY_STORAGE && e.newValue === null) {
          navigate('/login');
        }
      });
      clearInterval(intervalo);
    };
  }, [navigate]);

  return (
    <>
    </>
  )
}

export default App
