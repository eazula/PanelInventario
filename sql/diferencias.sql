-- Líneas inventariadas comparadas con el stock original.
-- porcentaje = cantidad inventariada / stock original * 100  (100 = coincide)
select almacen,
       zona,
       ubicacion,
       articulo,
       d_articulo                    descripcion,
       cantidad                      canti_invent,
       stock_original,
       cantidad - stock_original     diferencia,
       case when stock_original <> 0
            then round((cantidad * 100) / stock_original, 2)
       end                           porcentaje
  from dk_v_inventdik2026
 where almacen = :almacen
   and zona    = :zona
