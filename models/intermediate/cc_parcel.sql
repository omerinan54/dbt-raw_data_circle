WITH agg_parcel_product AS(
    SELECT
         parcel_id
       , COUNT(model_name) AS nb_model
       , SUM(quantity)     as qty
    FROM {{ ref("stg_raw__parcel_product")}}
    GROUP BY parcel_id     
) 
SELECT
    p.*
    , EXTRACT(MONTH FROM date_purchase) AS month_purchase
    , CASE
       WHEN date_cancelled IS NOT NULL THEN '4 - Cancelled'
       WHEN date_delivery  IS NOT NULL THEN '3 - Delivered'
       WHEN date_shipping  IS NOT NULL THEN '2 - Shipped'
       WHEN date_purchase  IS NOT NULL THEN '1 - In progress'  
      ELSE NULL
      END AS status
    , DATE_DIFF(date_shipping, date_purchase, DAY) AS expedition_time
    , DATE_DIFF(date_delivery, date_shipping, DAY) AS transport_time
    , DATE_DIFF(date_delivery, date_purchase, DAY) AS delivery_time
    , IF(DATE_DIFF(date_delivery, date_purchase, DAY)> 5, DATE_DIFF(date_delivery, date_purchase, DAY) -5, NULL ) AS delay
    , pp.qty
    , pp.nb_model
FROM {{ ref("stg_raw__parcel")}} as p
JOIN agg_parcel_product AS pp
 USING(parcel_id)