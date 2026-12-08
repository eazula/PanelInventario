-- Ubicaciones previstas en el inventario (dk_dik_inventario_ubi) que todavía no se han contado.
select codigo_empresa, codigo_almacen, codigo_zona, numero_ubicacion
  from stocks_detallado sd
 where codigo_empresa = :empresa
   and codigo_almacen = :almacen
   and codigo_zona    = :zona
   and not exists (select 1
                     from dk_dik_inventario k1
                    where k1.almacen   = sd.codigo_almacen
                      and k1.zona      = sd.codigo_zona
                      and k1.ubicacion = sd.numero_ubicacion)
   and exists (select 1
                 from dk_dik_inventario_ubi ubi
                where ubi.almacen   = sd.codigo_almacen
                  and ubi.zona      = sd.codigo_zona
                  and ubi.ubicacion = sd.numero_ubicacion)
 group by codigo_empresa, codigo_almacen, codigo_zona, numero_ubicacion
 order by numero_ubicacion
