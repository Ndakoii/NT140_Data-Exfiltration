##! local.zeek - cau hinh Zeek cho testbed Data Exfiltration (NT140 - De tai 06).
##! Sinh log co cau truc: conn.log, dns.log, http.log, ftp.log de phan tich
##! entropy, do dai ten truy van, tan suat va khoi luong (xem analysis/).

@load base/protocols/conn
@load base/protocols/dns
@load base/protocols/http
@load base/protocols/ftp
@load base/frameworks/notice

# Ghi JSON de analysis/ doc de dang bang Python.
@load policy/tuning/json-logs.zeek

# Them community_id vao conn.log (doi chieu voi Suricata/pcap).
@load policy/protocols/conn/community-id-logging.zeek

redef LogAscii::use_json = T;

# Ghi do dai ten truy van DNS vao dns.log de tinh dac trung do dai & entropy.
redef record DNS::Info += {
    query_len: count &log &optional;
};

event DNS::log_dns(rec: DNS::Info)
    {
    if ( rec?$query )
        rec$query_len = |rec$query|;
    }

# Ghi chu: entropy Shannon cua nhan con DNS duoc tinh offline bang
# analysis/entropy_dns.py tu dns.log (tranh tinh nang trong duong du lieu).
