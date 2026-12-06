# -*- coding: utf-8 -*-
"""Riscope 가상 조직 데이터 생성 스크립트.

실제 조직이나 실제 개인정보는 들어 있지 않습니다. 모든 이름과 숫자는 꾸며 낸 값입니다.
개인정보 종류 분류(piiTypes)와 근거 문장(rationale)은 Claude가 각 자료의 열 이름을 보고
미리 작성한 결과이며, 앱은 이 결과를 그대로 읽어 보여 줍니다.

실행: python3 tool/build_data.py  ->  assets/data/org.json
"""
import json, os, collections

ORG = {
    "name": "한빛대학교 봄축제 운영위원회",
    "kind": "가상 조직",
    "eventEnded": "2026-05-22",
    "today": "2026-12-03",
    "classificationSource": "Claude 사전 분류 (열 이름 기준, 가상 데이터)",
}

GROUPS = [
    ("g_all", "전체 운영위원"),
    ("g_exec", "임원단"),
    ("g_plan", "기획팀"),
    ("g_pr", "홍보팀"),
    ("g_ops", "운영팀"),
    ("g_fin", "회계"),
    ("g_ext", "외부 협력"),
]

ACCOUNTS = [
    ("a01", "김하늘", "위원장", ["g_all", "g_exec"], False),
    ("a02", "이서준", "부위원장", ["g_all", "g_exec"], False),
    ("a03", "박지우", "기획팀장", ["g_all", "g_plan"], False),
    ("a04", "최민서", "기획팀원", ["g_all", "g_plan"], False),
    ("a05", "정도윤", "홍보팀장", ["g_all", "g_pr"], False),
    ("a06", "강예린", "홍보팀원", ["g_all", "g_pr"], False),
    ("a07", "윤시우", "운영팀장", ["g_all", "g_ops"], False),
    ("a08", "임채원", "운영팀원", ["g_all", "g_ops"], False),
    ("a09", "한지호", "회계 담당", ["g_all", "g_fin"], False),
    ("a10", "오수아", "협찬 담당", ["g_all", "g_plan"], False),
    ("a11", "스튜디오 온", "영상 외주 업체", ["g_ext"], True),
    ("a12", "송태민", "전년도 위원장", ["g_all"], False),
]

# (id, 이름, 종류, 열 목록, 레코드 수, 개인정보 종류, Claude 분류 근거)
R = [
 ("r01","참가 신청자 명단","sheet",["이름","학번","학과","연락처"],1240,["name","studentId","dept","phone"],
  "이름과 학번, 연락처가 한 행에 함께 있어 한 사람을 바로 특정할 수 있습니다."),
 ("r02","참가 신청 폼 응답 원본","form",["이름","학번","연락처","이메일","알레르기 여부"],1240,["name","studentId","phone","email","health"],
  "알레르기 여부는 건강에 관한 정보로 민감정보에 해당합니다. 이름·연락처와 함께 있어 특정인의 건강 상태가 드러납니다."),
 ("r03","자원봉사자 명단","sheet",["이름","학번","연락처","봉사 시간대"],86,["name","studentId","phone"],
  "이름, 학번, 연락처가 함께 있어 개인을 특정할 수 있습니다."),
 ("r04","자원봉사 활동비 지급 명단","sheet",["이름","은행","계좌번호","지급액"],86,["name","account"],
  "이름과 계좌번호가 함께 있어 금융 사기에 악용될 수 있는 조합입니다."),
 ("r05","행사 보험 가입 명단","sheet",["이름","생년월일","주민등록번호","연락처"],132,["name","birth","rrn","phone"],
  "주민등록번호는 고유식별정보입니다. 유출되면 바꿀 수 없어 가장 엄격하게 다뤄야 합니다."),
 ("r06","의무실 이용 기록","sheet",["이름","학번","증상","조치 내용"],23,["name","studentId","health"],
  "증상과 조치 내용은 건강 정보(민감정보)이며, 이름·학번과 함께 기록돼 있습니다."),
 ("r07","부스 운영 신청서","form",["동아리명","대표자 이름","학번","연락처"],48,["name","studentId","phone"],
  "동아리 대표자의 이름, 학번, 연락처가 함께 있습니다."),
 ("r08","부스 배치도","image",[],0,[],
  "배치 도면만 있고 사람에 관한 정보는 없습니다."),
 ("r09","공연팀 연락처","sheet",["팀명","대표자 이름","연락처"],17,["name","phone"],
  "대표자 이름과 연락처가 함께 있어 연락 가능한 개인을 특정할 수 있습니다."),
 ("r10","초청 가수 계약서","doc",["매니저 이름","연락처","계약 금액","서명"],3,["name","phone","signature"],
  "매니저의 이름, 연락처와 자필 서명이 포함된 계약 문서입니다."),
 ("r11","협찬사 담당자 연락처","sheet",["회사명","담당자 이름","직함","연락처","이메일"],21,["name","phone","email"],
  "회사 담당자의 이름, 연락처, 이메일이 함께 있습니다."),
 ("r12","협찬 계약서 모음","folder",["담당자 이름","서명","사업자등록번호"],9,["name","signature"],
  "담당자 이름과 서명이 있습니다. 사업자등록번호는 법인 정보라 개인정보로 분류하지 않았습니다."),
 ("r13","경품 당첨자 명단","sheet",["이름","연락처","배송 주소"],30,["name","phone","address"],
  "이름, 연락처에 집 주소까지 있어 개인을 특정하고 찾아갈 수 있는 조합입니다."),
 ("r14","경품 수령 확인서","scan",["이름","학번","서명"],30,["name","studentId","signature"],
  "이름, 학번과 자필 서명이 스캔 이미지로 들어 있습니다."),
 ("r15","예산안","sheet",["항목","예산","집행액"],0,[],
  "금액 항목만 있고 사람에 관한 정보는 없습니다."),
 ("r16","지출 증빙 영수증","folder",["결제자 이름","결제 일시","금액"],64,["name"],
  "결제자 이름만 있고 다른 식별 정보와 결합돼 있지 않습니다."),
 ("r17","운영위원회 회의록","doc",["참석자 이름","안건","결정 사항"],14,["name"],
  "참석자 이름만 적혀 있습니다."),
 ("r18","운영위원 비상연락망","sheet",["이름","역할","연락처"],12,["name","phone"],
  "운영위원의 이름과 연락처가 함께 있습니다."),
 ("r19","운영위원 지원서","folder",["이름","학번","연락처","자기소개","증명사진"],41,["name","studentId","phone","photo"],
  "이름, 학번, 연락처에 얼굴 사진까지 있어 개인을 분명하게 특정할 수 있습니다."),
 ("r20","포스터 시안","image",[],0,[],
  "디자인 시안이며 사람에 관한 정보는 없습니다."),
 ("r21","홍보 영상 원본","video",["인터뷰 출연자 얼굴"],15,["photo"],
  "인터뷰 출연자의 얼굴이 담긴 영상입니다. 이름 등 다른 정보는 없습니다."),
 ("r22","현장 사진 원본","folder",["참가자 얼굴"],820,["photo"],
  "참가자의 얼굴이 찍힌 사진입니다. 이름 등 다른 정보는 없습니다."),
 ("r23","SNS 운영 계획","doc",["게시 일정","문구"],0,[],
  "게시 일정과 문구만 있습니다."),
 ("r24","SNS 계정 로그인 메모","doc",["계정 ID","비밀번호"],3,["credential"],
  "공식 계정의 ID와 비밀번호가 평문으로 적혀 있습니다. 개인정보는 아니지만 계정이 추가로 탈취될 수 있습니다."),
 ("r25","SNS 이벤트 응모자 명단","sheet",["인스타그램 ID","이름","연락처"],310,["name","phone","snsId"],
  "이름, 연락처에 SNS 계정까지 있어 온라인 활동과 개인을 연결할 수 있습니다."),
 ("r26","만족도 설문 응답","form",["학과","학년","자유 의견"],402,["dept"],
  "학과와 학년만 있어 이것만으로는 한 사람을 특정하기 어렵습니다."),
 ("r27","안전 관리 계획서","doc",["구역","점검 항목"],0,[],
  "구역과 점검 항목만 있습니다."),
 ("r28","안전요원 명단","sheet",["이름","연락처","자격증 번호"],20,["name","phone","license"],
  "이름, 연락처와 자격증 번호가 함께 있습니다."),
 ("r29","무대 일정표","sheet",["시간","팀명"],0,[],
  "시간과 팀명만 있습니다."),
 ("r30","차량 등록 명단","sheet",["이름","차량번호","연락처"],37,["name","phone","plate"],
  "이름, 연락처와 차량번호가 함께 있습니다."),
 ("r31","외부 업체 견적서","folder",["업체명","담당자 이름","연락처"],11,["name","phone"],
  "업체 담당자의 이름과 연락처가 있습니다."),
 ("r32","영상 외주 작업 폴더","folder",["인터뷰 영상 사본"],15,["photo"],
  "인터뷰 영상의 사본이 들어 있어 출연자의 얼굴이 담겨 있습니다."),
 ("r33","분실물 접수 대장","sheet",["이름","연락처","물품"],19,["name","phone"],
  "분실물을 접수한 사람의 이름과 연락처가 있습니다."),
 ("r34","미성년 참가자 보호자 동의서","scan",["참가자 이름","생년월일","보호자 이름","보호자 연락처","서명"],44,["name","birth","phone","signature"],
  "미성년자의 이름과 생년월일, 보호자의 연락처와 서명이 함께 있습니다."),
 ("r35","봉사 우수자 장학 추천 명단","sheet",["이름","학번","학과"],5,["name","studentId","dept"],
  "이름, 학번, 학과가 함께 있습니다."),
 ("r36","전년도 참가자 명단 (2025)","sheet",["이름","학번","학과","연락처"],1105,["name","studentId","dept","phone"],
  "작년 참가자의 이름, 학번, 연락처가 그대로 남아 있습니다."),
 ("r37","전년도 결산 보고서","doc",["항목","금액"],0,[],
  "금액 항목만 있습니다."),
 ("r38","인수인계 문서","doc",["담당자 이름","연락처","공용 계정 비밀번호"],8,["name","phone","credential"],
  "담당자 연락처와 함께 공용 계정의 비밀번호가 적혀 있습니다."),
 ("r39","티켓 예매 내역","sheet",["이름","연락처","결제 수단"],560,["name","phone"],
  "예매자의 이름과 연락처가 있습니다. 결제 수단은 종류만 기록돼 있습니다."),
 ("r40","공지사항 초안","doc",["제목","본문"],0,[],
  "공지 문구만 있습니다."),
]

# 권한: (자료, 대상 종류, 대상, 수준, 부여 사유, 마지막 열람 후 지난 일수 또는 None, 정리 후보 사유 또는 None)
ENDED = "행사 종료 후 195일이 지났고 그 뒤로 열람 기록이 없습니다."
G = []
def grant(res, kind, who, level, reason, last=None, cleanup=None):
    G.append((res, kind, who, level, reason, last, cleanup))

# 전체 운영위원
for r, why in [("r08","부스 위치 공유"),("r17","회의 내용 공유"),("r18","비상 연락"),("r20","시안 의견 수렴"),
               ("r23","게시 일정 공유"),("r27","안전 수칙 공유"),("r29","일정 공유"),("r40","공지 검토")]:
    grant(r, "group", "g_all", "view", why, 12)
grant("r01","group","g_all","view","행사 당일 입장 확인용",195,"행사 당일 입장 확인용으로 전체에 열었습니다. " + ENDED)
grant("r36","group","g_all","view","작년 규모 참고용",230,"참고용으로 전체에 열어 둔 작년 명단입니다. 230일간 열람 기록이 없습니다.")
grant("r15","group","g_all","view","예산 투명성 공개",40)

# 임원단
for r, why in [("r02","신청 현황 확인"),("r05","보험 가입 결재"),("r10","계약 결재"),("r12","협찬 계약 결재"),
               ("r19","운영위원 선발"),("r35","장학 추천 결재"),("r37","결산 참고"),("r38","인수인계"),("r11","협찬 현황 확인")]:
    grant(r, "group", "g_exec", "edit", why, 30)

# 기획팀
for r, why in [("r02","신청 접수 관리"),("r07","부스 배정"),("r09","공연 섭외"),("r26","설문 분석"),
               ("r34","미성년 참가 확인"),("r35","추천 명단 작성"),("r39","예매 현황 확인")]:
    grant(r, "group", "g_plan", "edit", why, 60)

# 홍보팀
for r, why in [("r21","영상 편집"),("r22","사진 선별"),("r23","게시물 작성"),("r24","공식 계정 운영"),("r25","이벤트 당첨자 선정"),("r26","후기 콘텐츠 제작")]:
    grant(r, "group", "g_pr", "edit", why, 20)

# 운영팀
for r, why in [("r03","봉사자 배치"),("r06","의무실 운영"),("r13","경품 배송"),("r14","수령 확인"),
               ("r28","안전요원 배치"),("r30","차량 출입 관리"),("r33","분실물 처리"),("r34","현장 확인")]:
    grant(r, "group", "g_ops", "edit", why, 90)

# 회계
for r, why in [("r04","활동비 지급"),("r15","예산 관리"),("r16","증빙 정리"),("r31","견적 비교"),("r39","매출 정산"),("r12","협찬금 정산")]:
    grant(r, "group", "g_fin", "edit", why, 25)

# 외부 협력
grant("r32","group","g_ext","edit","영상 편집 작업",150)
grant("r21","group","g_ext","view","편집용 원본 전달",170,"영상 납품이 끝난 뒤에도 원본 접근이 남아 있습니다. 170일간 열람 기록이 없습니다.")

# 개인 권한
grant("r22","user","a11","view","하이라이트 영상 제작용",170,"영상 납품이 끝났는데 외부 업체에 사진 원본 820건이 열려 있습니다.")
grant("r01","user","a11","view","문자 발송 대행 시 공유",201,"문자 발송 대행 때 외부 업체에 명단을 공유한 뒤 회수하지 않았습니다.")
grant("r36","user","a12","edit","작년 명단 작성자",230,"전년도 위원장의 편집 권한이 임기가 끝난 뒤에도 남아 있습니다.")
grant("r38","user","a12","edit","인수인계 작성자",280,"인수인계가 끝났는데 공용 계정 비밀번호가 적힌 문서의 편집 권한이 남아 있습니다.")
grant("r37","user","a12","edit","결산 보고서 작성자",300)
grant("r12","user","a12","view","작년 협찬 계약 참고",300,"임기가 끝난 전년도 위원장에게 올해 협찬 계약서가 열려 있습니다.")
grant("r19","user","a12","view","선발 면접 참여",260,"운영위원 선발이 끝났는데 지원서 41건이 계속 열려 있습니다.")
grant("r11","user","a10","edit","협찬사 연락",15)
grant("r12","user","a10","edit","협찬 계약 진행",35)
grant("r31","user","a10","view","협찬 물품 견적 확인",120)
grant("r05","user","a09","view","보험료 납부 확인",205,"보험료 납부 확인이 끝났는데 주민등록번호가 있는 명단이 계속 열려 있습니다.")
grant("r05","user","a08","view","행사 당일 가입 여부 확인",195,"행사 당일 확인용이었습니다. " + ENDED)
grant("r13","user","a06","view","당첨자 발표 게시물 작성",190,"당첨자 발표가 끝났는데 배송 주소가 있는 명단이 계속 열려 있습니다.")
grant("r01","user","a05","edit","안내 문자 발송",196,"안내 문자 발송이 끝난 뒤에도 편집 권한이 남아 있습니다.")
grant("r10","user","a03","view","공연 일정 조율",200,"공연이 끝났는데 계약서 열람 권한이 남아 있습니다.")
grant("r18","user","a07","edit","연락망 관리",10)
grant("r04","user","a01","view","활동비 지급 결재",180)
grant("r16","user","a01","view","지출 결재",45)
grant("r06","user","a02","view","안전 사고 보고 확인",194,"사고 보고 확인이 끝났는데 건강 정보가 있는 기록이 계속 열려 있습니다.")
grant("r25","user","a04","view","응모자 중복 확인",188,"중복 확인이 끝났는데 응모자 310건이 계속 열려 있습니다.")

# 자료에 적힌 비밀번호로 넘어갈 수 있는 계정. 자료를 여는 사람은 그 계정으로도 로그인할 수 있습니다.
# 인수인계 문서의 공용 계정은 해마다 위원장이 넘겨받아 쓰는 계정입니다.
UNLOCKS = {"r38": ["a01"]}

covered = {g[0] for g in G}
missing = [r[0] for r in R if r[0] not in covered]
assert not missing, missing

data = {
    "org": ORG,
    "groups": [{"id": i, "name": n} for i, n in GROUPS],
    "accounts": [{"id": i, "name": n, "role": ro, "groups": gs, "external": ex} for i, n, ro, gs, ex in ACCOUNTS],
    "resources": [{"id": i, "name": n, "kind": k, "columns": c, "records": rec,
                   "classification": {"piiTypes": p, "rationale": why},
                   **({"unlocks": UNLOCKS[i]} if i in UNLOCKS else {})} for i, n, k, c, rec, p, why in R],
    "grants": [{"id": "p%02d" % (n + 1), "resource": g[0], "granteeType": g[1], "grantee": g[2], "level": g[3],
                "reason": g[4], "lastAccessDays": g[5], "cleanupReason": g[6]} for n, g in enumerate(G)],
}
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "data", "org.json")
json.dump(data, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("accounts", len(ACCOUNTS), "resources", len(R), "grants", len(G), "cleanup", sum(1 for g in G if g[6]))

# ---- 앱과 독립적으로 계산한 검산 값 (test/exposure_test.dart 의 기대값) ----
HIGH_ALONE = {"rrn", "health", "credential"}
EXTRA = {"address", "account", "birth"}
DIRECT = {"phone", "studentId", "email", "snsId", "plate", "license", "signature"}
def grade(p):
    s = set(p)
    if not s: return "none"
    if s & HIGH_ALONE: return "high"
    if "name" in s and "phone" in s and s & EXTRA: return "high"
    if "name" in s and s & EXTRA: return "high"
    if "name" in s and s & DIRECT: return "medium"
    if "photo" in s: return "medium"
    return "low"
res = {r[0]: r for r in R}
def exposure(acc, revoked=()):
    groups = set(acc[3])
    ids = set()
    for n, g in enumerate(G):
        if "p%02d" % (n + 1) in revoked: continue
        if (g[1] == "user" and g[2] == acc[0]) or (g[1] == "group" and g[2] in groups):
            ids.add(g[0])
    pii = [i for i in ids if res[i][5]]
    return dict(resources=len(ids), pii=len(pii), records=sum(res[i][4] for i in pii),
                high=sum(1 for i in ids if grade(res[i][5]) == "high"))
cands = {"p%02d" % (n + 1) for n, g in enumerate(G) if g[6]}
print("grades", dict(collections.Counter(grade(r[5]) for r in R)))
for a in ACCOUNTS:
    print(a[0], a[1], exposure(a), "-> after cleanup", exposure(a, cands))

# ---- 조직 전체 요약과 정리 우선순위 검산 값 (test/overview_test.dart 의 기대값) ----
def applies(g, acc):
    return (g[1] == "user" and g[2] == acc[0]) or (g[1] == "group" and g[2] in acc[3])

def org(revoked=()):
    recs = [exposure(a, revoked)["records"] for a in ACCOUNTS]
    reach_high = sum(1 for a in ACCOUNTS if exposure(a, revoked)["high"] > 0)
    top = max(ACCOUNTS, key=lambda a: exposure(a, revoked)["records"])
    return dict(average=int(sum(recs) / len(recs) + 0.5), max=max(recs), maxAccount=top[0], reachHigh=reach_high)

def impact(n):
    """권한 n번 하나만 회수할 때: (자료가 닫히는 계정 수, 다른 경로로 계속 열리는 계정 수, 레코드 수)"""
    g = G[n]
    closed = still = 0
    for acc in ACCOUNTS:
        if not applies(g, acc):
            continue
        other = any(m != n and o[0] == g[0] and applies(o, acc) for m, o in enumerate(G))
        if other: still += 1
        else: closed += 1
    return closed, still, res[g[0]][4] if res[g[0]][5] else 0

print("org before", org(), "-> after cleanup", org(cands))
ranked = sorted(
    (("p%02d" % (n + 1),) + impact(n) for n, g in enumerate(G) if g[6]),
    key=lambda x: (-x[1] * x[3], -x[1], -x[3], x[0]),
)
for pid, closed, still, rec in ranked:
    print("impact", pid, "closed", closed, "still", still, "records", rec, "score", closed * rec)

# ---- 번지는 경로와 최소 차단 검산 값 (test/attack_path_test.dart 의 기대값) ----
import itertools
acc_by = {a[0]: a for a in ACCOUNTS}
PID = ["p%02d" % (n + 1) for n in range(len(G))]

def spread(start, revoked=()):
    """start 계정에서 시작해, 연 자료에 적힌 비밀번호로 다른 계정까지 넘어가며 여는 자료."""
    seen, order, reached = {start}, [start], set()
    for a in order:
        for n, g in enumerate(G):
            if PID[n] in revoked or not applies(g, acc_by[a]):
                continue
            reached.add(g[0])
    # 새로 연 자료에 비밀번호가 있으면 그 계정도 이어서 봅니다.
        for r in sorted(reached):
            for nxt in UNLOCKS.get(r, []):
                if nxt not in seen:
                    seen.add(nxt); order.append(nxt)
    pii = [i for i in reached if res[i][5]]
    return dict(resources=len(reached), records=sum(res[i][4] for i in pii),
                high={i for i in reached if grade(res[i][5]) == "high"}, taken=order[1:])

def min_cut_size(start):
    """민감 등급 높음 자료에 하나도 닿지 못하게 하려면 권한을 최소 몇 건 회수해야 하는지. 모든 조합을 작은 것부터 따져 봅니다."""
    if not spread(start)["high"]:
        return 0
    for k in range(1, 8):
        for combo in itertools.combinations(PID, k):
            if not spread(start, combo)["high"]:
                return k
    return None

for a in ACCOUNTS:
    s0 = spread(a[0])
    direct = exposure(a)
    print("spread", a[0], "resources", s0["resources"], "records", s0["records"], "high", len(s0["high"]),
          "taken", s0["taken"], "direct", direct["resources"], direct["records"])
for a in ("a12", "a11", "a06"):
    print("mincut", a, min_cut_size(a))
