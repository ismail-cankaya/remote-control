# Test sertifikaları

Yalnız testler içindir (gizli değildir). `test_*` sahte ajanın kimliği, `other_*` "kimliği değişmiş ajan" senaryosu için.
Yeniden üretmek: `openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout test_key.pem -out test_cert.pem -days 7300 -subj "/CN=rcontrol-test"`
