# 아이폰 실기기 테스트 (Mac 없이)

Mac이 없을 때 쓰는 방법이다.
1. GitHub의 Mac에서 서명하지 않은 앱(IPA)을 빌드한다.
2. 윈도우 PC에서 Sideloadly로 내 Apple ID 서명을 해서 아이폰에 설치한다.
3. 아이폰 앱이 같은 네트워크에 있는 노트북 서버(Flask, 5002번 포트)에 접속한다.

무료 Apple ID로 서명한 앱은 **7일 뒤 실행되지 않는다.** 그때 4단계를 다시 하면 된다. 다시 빌드할 필요는 없다.

## 1. 노트북 서버 켜기

```powershell
cd myproject
.\.venv\Scripts\activate
python app.py
```

- 처음 실행할 때 Windows 방화벽 창이 뜨면 Python 접근을 **허용**한다.
- 창이 안 떴거나 이미 거부했으면 관리자 PowerShell에서 아래를 실행한다.
  ```powershell
  New-NetFirewallRule -DisplayName "SignTalk 5002" -Direction Inbound -Protocol TCP -LocalPort 5002 -Action Allow -Profile Private,Public
  ```
- 노트북 IP를 확인한다: `ipconfig` → "무선 LAN 어댑터 Wi-Fi"의 IPv4 주소. 예: `172.20.10.3`
  - 노트북이 아이폰 개인용 핫스팟에 연결돼 있으면 보통 `172.20.10.x`다.
  - 같은 공유기 와이파이에 둘 다 연결해도 된다.
- 아이폰 사파리에서 `http://<노트북 IP>:5002/api/auth/health`를 열어 `healthy`가 보이면 연결된다.

## 2. 앱 빌드 (GitHub Actions)

`ios-build` 브랜치에 push하면 [`.github/workflows/ios-unsigned.yml`](../.github/workflows/ios-unsigned.yml)이 돈다. 15–25분 걸린다.

```bash
git push origin HEAD:ios-build
gh run watch                                   # 진행 상황
gh run download --name SignTalk-unsigned-ipa   # SignTalk.ipa 받기
```

- 빌드는 `flutter analyze`와 프레임 줄이기 테스트를 먼저 돌린다.
- 저장소가 공개라서 빌드 결과(IPA)는 GitHub 로그인한 누구나 받을 수 있다. 7일 뒤 지워진다.

## 3. 아이폰 준비

- USB로 PC에 연결하고 "이 컴퓨터를 신뢰" → 신뢰.
- iOS 16 이상: 설정 → 개인정보 보호 및 보안 → **개발자 모드** 켜기. 재시동이 필요하다. 이 메뉴는 4단계에서 앱을 한 번 설치한 뒤에 보일 수 있다.

## 4. Sideloadly로 설치 (윈도우)

1. 설치할 것
   - **iTunes, iCloud**: Microsoft Store판이 아니라 Apple 홈페이지의 "Windows용 다운로드" 판이어야 한다.
   - **Sideloadly**: https://sideloadly.io
2. Sideloadly를 열고 `SignTalk.ipa`를 끌어다 놓는다. 기기가 내 아이폰으로 잡혔는지 확인한다.
3. Apple ID를 넣고 Start를 누른다.
   - Sideloadly는 Apple이 만든 도구가 아니다. **테스트용 Apple ID를 따로 만들어 쓰는 것을 권한다.**
   - 2단계 인증 코드를 물으면 아이폰에 뜬 코드를 넣는다.
4. 아이폰: 설정 → 일반 → VPN 및 기기 관리 → 내 Apple ID → **신뢰**.

무료 Apple ID 제한: 한 번에 설치할 수 있는 서명 앱은 3개, 7일마다 새로 서명해야 한다.

## 5. 앱 설정과 확인

1. 앱을 열면 "로컬 네트워크" 허용을 묻는다 → **허용**. 거부했으면 설정 → SignTalk → 로컬 네트워크에서 켠다.
2. 로그인 화면 오른쪽 위 **서버 아이콘** → 노트북 IP(예: `172.20.10.3`)를 넣고 저장한다. 그다음 **앱을 완전히 껐다 켠다.**
3. 회원가입이나 로그인을 하고 학습 화면에서 카메라를 켠다 → 카메라 권한 허용.
4. 노트북 서버 로그를 본다.
   - `📱 디바이스 프레임 240x… 손목이 아래: True`가 나오면 회전이 맞다. 손을 세우고 확인한다.
   - `False`면 회전이 틀린 것이다. 서버를 끄고 `$env:DEVICE_CAMERA_ROTATION="270"` 등(0/90/180/270)을 넣고 다시 켠다.
   - ㅏ·ㅓ처럼 방향만 다른 글자가 서로 바뀌어 나오면 `$env:DEVICE_CAMERA_MIRROR="false"`(또는 `"true"`)로 바꿔 본다.
5. 응답이 밀리지 않는지 본다. 학습 화면에서 글자가 1초 안에 바뀌어야 한다.

## 문제가 생기면

| 증상 | 확인할 것 |
|---|---|
| 로그인 안 됨, "네트워크 오류" | 1단계 사파리 확인, 앱 서버 주소, 앱 재시작, 로컬 네트워크 허용, 방화벽 |
| 카메라 화면이 "사용할 수 없음" | 설정 → SignTalk → 카메라 허용 |
| 앱이 바로 꺼짐 | 7일 지났는지(4단계 다시), 개발자 모드 |
| 손을 못 찾음 | 밝은 곳, 손을 화면 가운데에. 서버 로그에 `📱` 줄이 아예 없으면 손 감지 실패 |
