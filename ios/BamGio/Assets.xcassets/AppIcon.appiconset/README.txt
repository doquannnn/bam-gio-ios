icon-1024.png dựng từ public/icon-512.png (phóng gấp đôi bằng sips).

Bản vẽ gốc nằm ở scripts/make-icons.py bên PWA — đó mới là nguồn của thiết kế
icon. Đổi thiết kế thì sửa ở đó, chạy lại, rồi phóng lại file này:

    sips -s format png -z 1024 1024 public/icon-512.png \
      --out ios/BamGio/Assets.xcassets/AppIcon.appiconset/icon-1024.png

Phóng lên có mất nét không: không thấy được. iPhone vẽ icon màn hình chính ở
180×180, tức là hệ thống thu 1024 xuống 180 — nhỏ hơn cả bản 512 gốc.
