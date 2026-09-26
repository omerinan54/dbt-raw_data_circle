SELECT
  *
 -- , AS month_purchase
  , CASE
      WHEN date_cancelled IS NOT NULL THEN 'cancelled'
      WHEN date_delivery  IS NOT NULL THEN 'delivered'
      WHEN date_shipping  IS NOT NULL THEN 'shipped'
      WHEN date_purchase  IS NOT NULL THEN 'In progress'  
      ELSE NULL
    END AS status
 -- , AS expedition_time
 -- , AS transport_time
 -- , AS delivery_time
 -- , AS delay
 -- , AS qty
 -- , AS nb_model
FROM {{ ref("stg_raw__parcel")}} 