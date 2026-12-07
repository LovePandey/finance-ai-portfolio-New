-- DATEV: unsigned amount with a Soll/Haben flag, German number and date formats.
-- Output is the common silver journal shape: signed local amount, debit positive.
select
    mandant                                         as entity,
    belegfeld1                                      as doc_id,
    cast(zeile as integer)                          as line_no,
    {{ parse_german_date('belegdatum') }}           as posting_date,
    trim(konto)                                     as local_account,
    kontobezeichnung                                as local_account_name,
    case soll_haben
        when 'S' then {{ parse_german_decimal('umsatz') }}
        when 'H' then -{{ parse_german_decimal('umsatz') }}
    end                                             as amount_local,
    buchungstext                                    as description,
    nullif(trim(partner), '')                       as partner_entity,
    _source_file,
    _loaded_at
from {{ source('bronze', 'datev_journal') }}
