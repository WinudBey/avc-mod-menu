# AVC Mod Menü (AV Director Life)

Bu proje, **AV Director Life** oyunu için UE4SS + Lua kullanarak oyun içi (UMG tabanlı) bir mod menüsü sağlar.

## Gereksinimler
- Node.js (geliştirme, test ve derleme için)
- Oyun klasöründe kurulu **UE4SS** (`AVDirectorLife/Binaries/Win64/dwmapi.dll` ve `ue4ss/`)

## Komutlar (`mod-src/` içinden)
- `npm install`: Geliştirme bağımlılığını (`fengari`) kurar.
- `npm run verify`: Sözdizimi denetimi, birim testleri, geliştirme derlemesi ve satır sınırı kontrolünü çalıştırır.
- `npm run verify:release`: `DEV_ONLY` blokları temizlenmiş sürüm derlemesini doğrular.
- `npm run deploy`: `dist/AVCModMenu` çıktısını `AVDirectorLife/Binaries/Win64/ue4ss/Mods/AVCModMenu` dizinine kopyalar ve `mods.txt` dosyasını günceller.

## Oyun İçi Tuşlar
- `F8`: Mod menüsünü aç / kapat
- `Yukarı / Aşağı Ok`: Satır seç
- `Enter`: Sayfayı aç veya eylemi çalıştır
- `Sol / Sağ Ok`: Ayar değerini değiştir
- `Backspace`: Önceki sayfaya dön
