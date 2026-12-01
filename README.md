# 📦 Circle Parcel Logistics — dbt & BigQuery ELT Projesi

![dbt](https://img.shields.io/badge/dbt-FF694B?style=for-the-badge&logo=dbt&logoColor=white)
![Google BigQuery](https://img.shields.io/badge/Google_BigQuery-4285F4?style=for-the-badge&logo=googlebigquery&logoColor=white)
![SQL](https://img.shields.io/badge/BigQuery_SQL-336791?style=for-the-badge&logo=postgresql&logoColor=white)
![Data Modeling](https://img.shields.io/badge/ELT-Staging_%E2%86%92_Intermediate-009688?style=for-the-badge)

> Ham kargo (`raw_cc_parcel`) ve ürün-kargo (`raw_cc_parcel_product`) verilerini **Google BigQuery** ve **dbt (data build tool)** kullanarak temizleyen, standardize eden, sipariş yaşam döngüsü durumlarını ve teslimat/gecikme KPI'larını hesaplayan modüler ELT veri modelleme projesi.

---

## 📑 İçindekiler
- [Proje Özeti](#-proje-özeti)
- [Veri Mimarisi & Lineage (Soy Ağacı)](#-veri-mimarisi--lineage-soy-ağacı)
- [Kullanılan Teknolojiler](#-kullanılan-teknolojiler)
- [Veri Kaynakları & Testler](#-veri-kaynakları--testler)
- [Model Katmanları & İş Mantığı](#-model-katmanları--iş-mantığı)
  - [1. Staging Katmanı](#1-staging-katmanı-modelsstagingraw)
  - [2. Intermediate Katmanı](#2-intermediate-katmanı-modelsintermediate)
  - [3. Marts Katmanı](#3-marts-katmanı-modelsmarts)
- [Proje Klasör Yapısı](#-proje-klasör-yapısı)
- [Kurulum ve Çalıştırma](#-kurulum-ve-çalıştırma)
- [İletişim](#-İletişim)

---

## 🎯 Proje Özeti

Bu projede e-ticaret / kargo lojistik operasyonlarına ait ham BigQuery tabloları **dbt** ile çok katmanlı (Staging → Intermediate → Marts) bir yapıya dönüştürülmektedir:

- Tutarsız büyük/küçük harf biçimine sahip ham kolon adlarının (`Parcel_id`, `Date_purCHase`, `Model_mAME` vb.) `snake_case` standardına getirilmesi,
- Metin formatındaki tarih alanlarının (`%b %e, %Y`) BigQuery `DATE` tipine dönüştürülmesi,
- Kargo paketlerinin yaşam döngüsü aşamalarının (`1 - In progress`, `2 - Shipped`, `3 - Delivered`, `4 - Cancelled`) sınıflandırılması,
- Hazırlık (`expedition_time`), taşıma (`transport_time`), toplam teslimat (`delivery_time`) ve **5 günlük SLA üzerindeki gecikme (`delay`)** metriklerinin hesaplanması,
- Paket ve ürün-paket kırılımında analize hazır modellerin üretilmesi ve kaynak seviyesinde veri kalitesi testlerinin uygulanması.

---

## 🏗️ Veri Mimarisi & Lineage (Soy Ağacı)

```mermaid
flowchart LR
    S1[("raw.parcel<br/>(raw_cc_parcel)")] --> STG1["stg_raw__parcel<br/>(View)"]
    S2[("raw.parcel_product<br/>(raw_cc_parcel_product)")] --> STG2["stg_raw__parcel_product<br/>(View)"]

    STG1 --> INT1["cc_parcel<br/>(View - Kargo Bazlı KPI)"]
    STG2 --> INT1

    INT1 --> INT2["cc_parcel_product<br/>(View - Ürün & Kargo Detay)"]
    STG2 --> INT2

    INT1 -.-> MARTS["marts/<br/>(Table Materialization)"]
    INT2 -.-> MARTS
```

---

## 🛠️ Kullanılan Teknolojiler

### 🗄️ Data Warehouse (Veri Deposu)
- **Google BigQuery:** Ham `dbt_raw_data_circle` şemasının barındırılması, `PARSE_DATE`, `DATE_DIFF`, `EXTRACT` gibi BigQuery SQL fonksiyonlarıyla analitik dönüşümlerin yürütülmesi.

### 🔄 Data Transformation & Quality (Veri Dönüştürme & Test)
- **dbt (data build tool):** Modüler SQL modelleme (`ref` & `source` bağımlılık yönetimi), katman bazlı materyalizasyon yapılandırması (`marts` için `+materialized: table`, diğer modeller için varsayılan `view`) ve otomatik veri kalitesi testleri.

---

## 🧪 Veri Kaynakları & Testler

Kaynak tanımları ve veri bütünlüğü testleri [`models/schema.yml`](models/schema.yml) dosyasında yapılandırılmıştır (`schema: dbt_raw_data_circle`):

| Kaynak (`source`) | BigQuery Tablosu | Uygulanan Testler | Açıklama |
| :--- | :--- | :--- | :--- |
| `raw.parcel` | `raw_cc_parcel` | `Parcel_id`: `unique`, `not_null`<br>`Date_purCHase`: `not_null` | Paket bazlı ana kargo, taşıyıcı, öncelik ve tarih kayıtları |
| `raw.parcel_product` | `raw_cc_parcel_product` | `CONCAT(ParCEL_id \|\| '-' \|\| Model_mAME)`: `unique` | Paket içindeki ürün (`Model_mAME`) ve adet (`QUANTITY`) kayıtları |

---

## 🧩 Model Katmanları & İş Mantığı

### 1. Staging Katmanı (`models/staging/raw/`)
Ham kaynak tablolarla birebir eşleşen, temizleme ve tip dönüşümü yapan **view** modelleri:

- **`stg_raw__parcel.sql`**
  - Kaynak: `{{ source('raw', 'parcel') }}`
  - Kolon standardizasyonu: `parcel_id`, `parcel_tracking`, `transporter`, `priority`
  - Tarih dönüşümü (`PARSE_DATE('%b %e, %Y', ...)`): `date_purchase`, `date_shipping`, `date_delivery`, `date_cancelled`
- **`stg_raw__parcel_product.sql`**
  - Kaynak: `{{ source('raw', 'parcel_product') }}`
  - Kolon standardizasyonu: `parcel_id`, `model_name`, `quantity`

---

### 2. Intermediate Katmanı (`models/intermediate/`)
İş kurallarının, toplulaştırmaların (aggregation) ve lojistik süre metriklerinin hesaplandığı katman:

- **`cc_parcel.sql`** *(Kargo / Parcel Seviyesi)*
  - `stg_raw__parcel_product` üzerinden paket başına **çeşit sayısı (`nb_model`)** ve **toplam ürün adedi (`qty`)** hesaplanır, `stg_raw__parcel` ile `parcel_id` üzerinden birleştirilir.
  - Satın alma ayı (`month_purchase`) çıkarılır.
  - **Sipariş Durumu (`status`):**
    - `4 - Cancelled` → `date_cancelled IS NOT NULL`
    - `3 - Delivered` → `date_delivery IS NOT NULL`
    - `2 - Shipped` → `date_shipping IS NOT NULL`
    - `1 - In progress` → `date_purchase IS NOT NULL`
  - **Lojistik Süre Metrikleri (Gün cinsinden `DATE_DIFF`):**
    - `expedition_time`: Satın alma → Kargoya veriliş süresi (`date_shipping - date_purchase`)
    - `transport_time`: Kargoya veriliş → Teslimat süresi (`date_delivery - date_shipping`)
    - `delivery_time`: Toplam uçtan uca teslimat süresi (`date_delivery - date_purchase`)
    - `delay`: Teslimat süresi **5 günü** aşıyorsa gecikme gün sayısı (`delivery_time - 5`), aksi halde `NULL`

- **`cc_parcel_product.sql`** *(Kargo + Ürün Modeli Seviyesi)*
  - `cc_parcel` ile `stg_raw__parcel_product` modellerini `parcel_id` üzerinden birleştirerek her ürün satırı (`model_name`, `qty`) için paket durumu, taşıyıcı, öncelik ve tüm teslimat/gecikme KPI'larını tek görünümde sunar.

---

### 3. Marts Katmanı (`models/marts/`)
- `dbt_project.yml` içerisinde `marts` klasörü altındaki modellerin **`table`** (`+materialized: table`) olarak üretilmesi yapılandırılmıştır.
- İş birimlerinin doğrudan tüketeceği final mart modelleri ve dokümantasyonu (`marts.yml`) için ayrılmıştır.

---

## 📁 Proje Klasör Yapısı

```text
dbt-raw_data_circle/
├── dbt_project.yml                    # Proje ayarları (marts: +materialized: table)
├── models/
│   ├── schema.yml                     # BigQuery kaynakları (raw_cc_parcel, raw_cc_parcel_product) ve testler
│   ├── staging/
│   │   └── raw/
│   │       ├── stg_raw__parcel.sql
│   │       └── stg_raw__parcel_product.sql
│   ├── intermediate/
│   │   ├── intermediate.yml
│   │   ├── cc_parcel.sql
│   │   └── cc_parcel_product.sql
│   └── marts/
│       └── marts.yml
├── analyses/
├── macros/
├── seeds/
├── snapshots/
├── tests/
└── README.md
```

---

## ⚙️ Kurulum ve Çalıştırma

1. **Repoyu klonlayın:**
   ```bash
   git clone https://github.com/omerinan54/dbt-raw_data_circle.git
   cd dbt-raw_data_circle
   ```

2. **BigQuery bağlantısını (`profiles.yml`) doğrulayın:**
   - `~/.dbt/profiles.yml` dosyasında `default` profilinin Google BigQuery projenize ve `dbt_raw_data_circle` veri setine erişecek şekilde tanımlı olduğundan emin olun.
   ```bash
   dbt debug
   ```

3. **Modelleri çalıştırın ve veri kalitesi testlerini yürütün:**
   ```bash
   dbt run
   dbt test
   ```

4. **dbt dokümantasyonunu ve Lineage grafiğini görüntüleyin:**
   ```bash
   dbt docs generate
   dbt docs serve
   ```

---

## 👤 İletişim

- **Geliştirici:** Omer Faruk Inan
- **GitHub:** [omerinan54](https://github.com/omerinan54)
- **LinkedIn:** [omerfarukinan](https://www.linkedin.com/in/omerfarukinan)
