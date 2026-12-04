# Selectable cartoon characters (original designs, drawn procedurally by avatar.gd).
# Picking a character is cosmetic only: it never changes the score.
extends RefCounted

# skin, hair, iris, shirt colours · hair: 0 spiky, 1 long, 2 mohawk-spikes, 3 bun, 4 side-swept · acc: 0 none, 1 glasses, 2 headphones, 3 headband · mouth: 0 smile, 1 open, 2 smirk
const CHARS := [
	{"name": "CIPHER", "vibe": "ถอดรหัสทุกอย่าง", "skin": "f1c27d", "hair": "1b1b2f", "iris": "39ff88", "shirt": "14213d", "hair_style": 0, "acc": 1, "mouth": 2},
	{"name": "PIXEL", "vibe": "ตาไวเรื่องดีไซน์", "skin": "ffe0bd", "hair": "ff6fb5", "iris": "ff3ea5", "shirt": "3a0ca3", "hair_style": 1, "acc": 0, "mouth": 0},
	{"name": "KERNEL", "vibe": "ชอบอยู่ลึกถึงแก่น", "skin": "c68642", "hair": "2b2d42", "iris": "4dd0e1", "shirt": "264653", "hair_style": 4, "acc": 2, "mouth": 1},
	{"name": "NOVA", "vibe": "ไอเดียระเบิดเป็นดาว", "skin": "f5d0b0", "hair": "e8c07d", "iris": "ffd166", "shirt": "6a040f", "hair_style": 3, "acc": 3, "mouth": 0},
	{"name": "BYTE", "vibe": "เล็กแต่แม่น", "skin": "e0ac69", "hair": "3d2314", "iris": "8d6e63", "shirt": "1d3557", "hair_style": 2, "acc": 0, "mouth": 1},
	{"name": "ECHO", "vibe": "ฟังเก่ง จับประเด็นไว", "skin": "ffdbac", "hair": "9b5de5", "iris": "7aa2ff", "shirt": "2b2d42", "hair_style": 1, "acc": 2, "mouth": 2},
	{"name": "VECTOR", "vibe": "มีทิศทางชัดเจน", "skin": "8d5524", "hair": "1b1b2f", "iris": "ffd166", "shirt": "3a0ca3", "hair_style": 0, "acc": 3, "mouth": 0},
	{"name": "LUMEN", "vibe": "ส่องให้เห็นทางออก", "skin": "ffe0bd", "hair": "f4f1de", "iris": "4dd0e1", "shirt": "264653", "hair_style": 4, "acc": 1, "mouth": 0},
	{"name": "RUNE", "vibe": "เขียนตำนานไว้ให้คนรุ่นหลัง", "skin": "f1c27d", "hair": "6b3e26", "iris": "39ff88", "shirt": "6a040f", "hair_style": 3, "acc": 1, "mouth": 2},
	{"name": "NEON", "vibe": "พลังเต็มร้อยตลอดเวลา", "skin": "c68642", "hair": "4dd0e1", "iris": "ff3ea5", "shirt": "14213d", "hair_style": 2, "acc": 2, "mouth": 1},
	{"name": "ORBIT", "vibe": "มองภาพรวมทั้งระบบ", "skin": "f5d0b0", "hair": "2b2d42", "iris": "7aa2ff", "shirt": "1d3557", "hair_style": 1, "acc": 1, "mouth": 0},
	{"name": "SPARK", "vibe": "จุดไฟให้ทีม", "skin": "e0ac69", "hair": "ff6fb5", "iris": "ffd166", "shirt": "264653", "hair_style": 0, "acc": 0, "mouth": 1},
	{"name": "GLITCH", "vibe": "หาบั๊กเจอก่อนใคร", "skin": "ffdbac", "hair": "39ff88", "iris": "39ff88", "shirt": "2b2d42", "hair_style": 2, "acc": 1, "mouth": 2},
	{"name": "SHADOW", "vibe": "เงียบแต่เฝ้าระวังทุกอย่าง", "skin": "8d5524", "hair": "1b1b2f", "iris": "ff3ea5", "shirt": "14213d", "hair_style": 4, "acc": 0, "mouth": 2},
	{"name": "MOCHI", "vibe": "นุ่มนวล ประสานทุกคน", "skin": "ffe0bd", "hair": "e8c07d", "iris": "8d6e63", "shirt": "3a0ca3", "hair_style": 3, "acc": 2, "mouth": 0},
	{"name": "TURBO", "vibe": "ส่งงานไวเป็นลมกรด", "skin": "f1c27d", "hair": "6a040f", "iris": "4dd0e1", "shirt": "6a040f", "hair_style": 0, "acc": 3, "mouth": 1},
	{"name": "SAGE", "vibe": "คิดก่อนพูดเสมอ", "skin": "c68642", "hair": "f4f1de", "iris": "39ff88", "shirt": "1d3557", "hair_style": 1, "acc": 1, "mouth": 2},
	{"name": "ZERO", "vibe": "เริ่มจากศูนย์ได้ทุกครั้ง", "skin": "f5d0b0", "hair": "3d2314", "iris": "7aa2ff", "shirt": "264653", "hair_style": 4, "acc": 3, "mouth": 0},
]
