class_name CinematicLook
extends CinematicShot
## Göz planı: kamera kahramanın başında durur, look_at_point'e bakar (issue #169).
## Beden de yaşar: nefes, ağırlık değiştirme, sendeleme, irkilme (CinematicEye).
## camera_point ve clear_from kullanılmaz: başın yeri CinematicDirector.eye_point'ten gelir.

## Kafanın dönüş çabukluğu. Küçük: yorgun, sersem. Büyük: panik.
@export_range(1.0, 16.0, 0.5) var pace: float = 8.0
## 0: yorgun, derin nefes. 1: panik, hızlı nefes ve titreyen kafa.
@export_range(0.0, 1.0, 0.05) var energy: float = 0.4
## Sendeleme: x sağa, y geriye (m), bakılan yöne göre.
@export var step: Vector2 = Vector2.ZERO
## Dizlerin kırılması: baş bu kadar alçalır (m).
@export_range(0.0, 0.4, 0.01, "suffix:m") var crouch: float = 0.0
## Plan başlarken irkilir: baş çöker, ufuk kısa süre yatar.
@export var flinch: bool = false
## Plan başladıktan bu kadar sonra başını hafifçe sallar (evet). 0: sallamaz.
@export_range(0.0, 10.0, 0.05, "suffix:s") var nod_delay: float = 0.0
