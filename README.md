# Forgetting My Ex

Export HTML autocontenido (27 dic 2026) de la app "Forgetting My Ex" para auditoría externa (Claude).

- `index.html`: app completa en un solo archivo (7.2 MB, assets inline). Abrir en navegador o servir estático.
- Sin secretos ni claves: verificado por grep (api key/secret/password/token/supabase) antes de subir.

## Contexto para auditoría
- Salón 3D caminable para soltar a un ex: mural de historias, escenarios (sala, baño, parque, comedor, Venecia, etc.), personaje hombre/mujer de luto, colocar historia/foto en marcos y sillas.
- Nivel gráfico "Cine" con 12 técnicas (noise procedural, normal/roughness maps, AO, sombras suaves, SSS, reflexión planar, caustics, fresnel, niebla volumétrica, bloom, ACES).
- Problema reportado por el usuario en PC: fondo/halo blanco excesivo alrededor de marcos/fotos. Correcciones aplicadas en esta versión: bloom=0, halos aditivos y niebla volumétrica desactivados, rim light 0, paleta oscura cálida forzada (también con sistema en modo claro), paredes/techos/paspartú oscurecidos.
- Auditar: ¿queda alguna fuente de blanco/halo? Rendimiento, errores JS, accesibilidad, móvil vs PC.

## Uso
```bash
python3 -m http.server 8000
# abrir http://localhost:8000
```

## Desahogo público (GitHub Pages + Supabase)
- `index.html`: app pública con apodos (18+, aviso "Esto lo podrá leer cualquiera",
  500 caracteres, destinos/rituales, reacciones fijas, denuncia, borrado propio).
- `juego.html`: salón 3D anterior, intacto.
- `supabase/fme_setup.sql`: tablas + RLS + RPCs de moderación en servidor.
  Activación (una vez): Supabase Dashboard → SQL Editor, cambiar la clave de
  moderación en el SQL y Run. Sin eso, la página avisa "backend pendiente".
- La clave publishable del frontend es pública por diseño; anon no accede a
  tablas directo (RLS sin policies), solo a RPCs SECURITY DEFINER con filtro.
- Moderación: abrir la página con `?admin` e ingresar la clave elegida.
