-- Total de ubicaciones previstas en el inventario (para calcular el avance).
select count(distinct numero_ubicacion) total
  from stocks_detallado sd
 where codigo_empresa = :empresa
   and codigo_almacen = :almacen
   and codigo_zona    = :zona
   and exists (select 1
                 from dk_dik_inventario_ubi ubi
                where ubi.almacen   = sd.codigo_almacen
                  and ubi.zona      = sd.codigo_zona
                  and ubi.ubicacion = sd.numero_ubicacion)
