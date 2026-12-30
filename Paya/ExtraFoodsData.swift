import Foundation

// MARK: - More foods: chicken and meat parts, fish, grains, ingredients, Azerbaijani dishes
//
// Same row format as CommonFoodsData (13 fields, "|" separated, per 100 g or 100 ml):
//   id|name|emoji|category|kcal|protein|carbs|fat|fiber|eachG|flags|portions|aliases
// Plain foods: typical USDA FoodData Central values (rounded). Home-cooked dishes (plov, dolma,
// qutab ...) are TYPICAL recipes, not lab values: real dishes vary a lot by cook. They are marked
// "typical" in the name where it matters. NOT machine-verified against live USDA (see docs/design/18).
// Every row is also checked by tools/food_logic_test (Atwater check + sane portions + unique ids).

enum ExtraFoodsData {
    static let rows = """
chicken_thigh_skinless|Chicken thigh, skinless, cooked|🍗|Protein|179|24.8|0|8.2|0|||thigh=90;serving=100|skinless chicken thigh,chicken thigh no skin,toyuq budu,tavuk but,куриное бедро
chicken_drumstick|Chicken drumstick, with skin, cooked|🍗|Protein|216|27|0|11.6|0|||drumstick=75;serving=100|drumstick,chicken drumstick,chicken leg,toyuq qaldiri,baldır,tavuk baget,куриная голень
chicken_drumstick_skinless|Chicken drumstick, skinless, cooked|🍗|Protein|155|24.2|0|6.2|0|||drumstick=60;serving=100|skinless drumstick,drumstick no skin
chicken_wing_cooked|Chicken wing, with skin, cooked|🍗|Protein|254|27.5|0|15.9|0|||wing=34;serving=100|chicken wing,chicken wings,buffalo wings,toyuq qanadi,tavuk kanat,куриные крылья
chicken_breast_skin|Chicken breast, roasted with skin|🍗|Protein|197|29.8|0|8.5|0|||breast=130;serving=100|chicken breast with skin,roast chicken breast
chicken_heart|Chicken heart, cooked|🥩|Protein|185|26.4|0.1|8.5|0|||serving=85;heart=5|chicken hearts,toyuq urayi,tavuk yurek,куриные сердечки
chicken_gizzard|Chicken gizzard, cooked|🥩|Protein|154|30.4|0|3.5|0|||serving=85|gizzard,chicken gizzards,toyuq mədəsi,tavuk taşlık,куриные желудки
chicken_mince|Ground chicken, cooked|🍗|Protein|189|27.4|0|8.1|0|||serving=100|ground chicken,minced chicken,chicken mince,toyuq qiyməsi,tavuk kıyma,куриный фарш
chicken_tenderloin|Chicken tenderloin, cooked|🍗|Protein|150|28|0|3.5|0|||piece=40;serving=100|chicken tender,chicken tenderloin,chicken strips
turkey_ground|Ground turkey, cooked|🦃|Protein|203|27|0|10.4|0|||serving=100|ground turkey,turkey mince,hindi qiyməsi,hindi kıyma
turkey_thigh|Turkey thigh, cooked|🦃|Protein|173|27.5|0|6.6|0|||serving=100|turkey leg,turkey thigh,hindi budu
duck_roast|Duck, roasted with skin|🦆|Protein|337|19|0|28.4|0|||serving=100|duck,roast duck,ordak,ördek,утка
goose_roast|Goose, roasted|🦆|Protein|305|25.2|0|22.3|0|||serving=100|goose,qaz,kaz,гусь
rabbit|Rabbit, cooked|🍖|Protein|173|33|0|4.2|0|||serving=100|rabbit,dovşan,tavşan,кролик
beef_ribeye|Beef ribeye steak, cooked|🥩|Protein|291|24|0|21|0|||steak=200;serving=100|ribeye,rib eye,entrecote,antrikot
beef_heart|Beef heart, cooked|🥩|Protein|165|28.5|0.1|5.5|0|||serving=100|beef heart,mal urəyi,dana kalp,сердце говяжье
beef_tongue|Beef tongue, cooked|🥩|Protein|283|19|0|22|0|||slice=40;serving=100|tongue,beef tongue,dil,dana dili,язык говяжий
beef_kidney|Beef kidney, cooked|🥩|Protein|144|25.3|0|4.7|0|||serving=85|kidney,beef kidney,bubrek,böbrek,почки
veal|Veal, cooked|🥩|Protein|196|31|0|7|0|||serving=100|veal,dana eti,телятина
lamb_chop|Lamb chop, cooked|🍖|Protein|282|25|0|20|0|||chop=80;serving=100|lamb chop,lamb chops,qoyun kotleti,kuzu pirzola
lamb_liver|Lamb liver, cooked|🍖|Protein|187|29.6|3.8|5.3|0|||serving=85|lamb liver,qoyun ciyəri,kuzu ciğer
sea_bass|Sea bass, cooked|🐟|Protein|124|23.6|0|3.2|0|||fillet=150;serving=100|sea bass,levrek,lavrak,сибас
herring|Herring, cooked|🐟|Protein|203|23|0|11.6|0|||fillet=100|herring,siyənək,ringa,sel'd,сельдь
anchovy|Anchovy, canned|🐟|Protein|210|28.9|0|9.7|0|||piece=4;serving=30|anchovies,hamsi,килька
sturgeon|Sturgeon, cooked|🐟|Protein|135|19|0|6|0|||fillet=150;serving=100|sturgeon,nərə,mersin,осётр
zander|Pike-perch (zander), cooked|🐟|Protein|118|24.5|0|2.2|0|||fillet=150;serving=100|zander,pike perch,sudak,судак
squid|Squid, cooked|🦑|Protein|175|17.9|7.8|7.5|0|||serving=100|squid,calamari,kalmar,кальмар
crab_sticks|Crab sticks (surimi)|🦀|Protein|95|7.6|15|0.5|0|15||stick=15;serving=60|crab sticks,surimi,krab cubuqlari,yengeç çubuğu,крабовые палочки
rice_basmati|Basmati rice, cooked|🍚|Grains|121|3.5|25|0.4|0.4|||cup=160;bowl=200|basmati,basmati rice,basmati düyü
rice_jasmine|Jasmine rice, cooked|🍚|Grains|130|2.7|28.2|0.3|0.4|||cup=160;bowl=200|jasmine rice,jasmin düyü
rice_black|Black rice, cooked|🍚|Grains|140|3.5|29|1.2|1.2|||cup=160;bowl=180|black rice,forbidden rice,qara düyü,siyah pirinç,чёрный рис
rice_wild|Wild rice, cooked|🍚|Grains|101|4|21.3|0.3|1.8|||cup=164;bowl=180|wild rice
rice_red|Red rice, cooked|🍚|Grains|123|2.8|25.5|1|1.5|||cup=160;bowl=180|red rice,qırmızı düyü
split_peas|Split peas, cooked|🫛|Legumes|118|8.3|21|0.4|8.3|||cup=196;serving=150|split peas,yellow peas,noxud pyuresi
fava_beans|Fava beans, cooked|🫘|Legumes|110|7.6|19.7|0.4|5.4|||cup=170;serving=120|fava beans,broad beans,bakla,конские бобы
black_eyed_peas|Black-eyed peas, cooked|🫘|Legumes|116|7.7|20.8|0.5|6.5|||cup=171;serving=120|black eyed peas,lobya,börülce,лобия
lentil_soup|Lentil soup|🍲|Meals|70|4.5|10|1.5|2|||bowl=350;serving=250|lentil soup,mercimək şorbası,mercimek çorbası,чечевичный суп
chicken_soup|Chicken soup|🍲|Meals|37|3|3|1.5|0.3|||bowl=350;serving=250|chicken soup,toyuq şorbası,tavuk çorbası,куриный суп
tomato_soup|Tomato soup|🍲|Meals|40|1|7|1|1|||bowl=350;serving=250|tomato soup,pomidor şorbası,domates çorbası
shawarma|Shawarma / doner wrap|🌯|Meals|200|12|20|8|1.5|||wrap=250;serving=250|shawarma,doner,doner wrap,şaurma,döner,шаурма,dönər,doner kebab
dill|Dill, fresh|🌿|Veg|43|3.5|7|1.1|2.1|||handful=10;tbsp=3|dill,şüyüd,dereotu,укроп
cilantro|Cilantro (coriander), fresh|🌿|Veg|23|2.1|3.7|0.5|2.8|||handful=10;tbsp=2|cilantro,coriander,keşniş,kişniş,кинза
mint|Mint, fresh|🌿|Veg|44|3.3|8.4|0.7|6.8|||handful=10;tbsp=3|mint,nanə,nane,мята
basil|Basil, fresh|🌿|Veg|23|3.2|2.7|0.6|1.6|||handful=10;tbsp=3|basil,reyhan,базилик
spring_onion|Spring onion (scallion)|🧅|Veg|32|1.8|7.3|0.2|2.6|15||stalk=15;handful=30|spring onion,scallion,green onion,yaşıl soğan,taze soğan,зелёный лук
turnip|Turnip, cooked|🥔|Veg|22|0.7|5.1|0.1|1.8|||serving=100|turnip,şalğam,şalgam,репа
kohlrabi|Kohlrabi|🥬|Veg|27|1.7|6.2|0.1|3.6|140||kohlrabi=140|kohlrabi,kələm-yumru
chard|Swiss chard, cooked|🥬|Veg|20|1.9|4.1|0.1|2.1|||cup=175;serving=100|chard,swiss chard,pazı,свёкла листовая
sorrel|Sorrel (turşəng)|🥬|Veg|22|2|3.2|0.7|2.9|||handful=20;serving=50|sorrel,turşəng,kuzukulağı,щавель
kimchi|Kimchi|🥬|Veg|15|1.1|2.4|0.5|1.6|||serving=50|kimchi
sun_dried_tomato|Sun-dried tomatoes|🍅|Veg|258|14|56|3|12.3|||piece=3;serving=30|sun dried tomato,sun-dried tomatoes
cornelian_cherry|Cornelian cherry (zoğal)|🍒|Fruit|44|1|9.7|0.3|1.5|||cup=150;handful=40|cornelian cherry,zoğal,kızılcık,кизил
cherry_plum|Cherry plum (alça)|🍑|Fruit|34|0.5|8|0.2|1|30||plum=30;handful=100|cherry plum,alça,alıç,erik,алыча
sour_cherry|Sour cherry (vişnə)|🍒|Fruit|50|1|12.2|0.3|1.6|||cup=155;handful=60|sour cherry,vişnə,vişne,вишня
blackcurrant|Blackcurrant|🫐|Fruit|63|1.4|15.4|0.4|0|||cup=112;handful=50|blackcurrant,qara qarağat,siyah frenk üzümü,чёрная смородина
gooseberry|Gooseberry|🫐|Fruit|44|0.9|10.2|0.6|4.3|||cup=150;handful=50|gooseberry,motal,bektaşi üzümü,крыжовник
pomelo|Pomelo|🍊|Fruit|38|0.8|9.6|0|1|||pomelo=300;serving=100|pomelo,pomelo meyvəsi
dried_apple|Dried apple|🍎|Fruit|243|0.9|65.9|0.3|8.7|||handful=30;serving=40|dried apple,apple chips
sunflower_oil|Sunflower oil|🌻|Fats|884|0|0|100|0||L|tbsp=13.6;tsp=4.5|sunflower oil,vegetable oil,cooking oil,günəbaxan yağı,ayçiçek yağı,подсолнечное масло
ghee|Ghee / clarified butter|🧈|Fats|900|0|0|100|0|||tbsp=13;tsp=4.5|ghee,clarified butter,yağ,süzme tereyağı,топлёное масло
vinegar|Vinegar|🍶|Fats|18|0|0.04|0|0||L|tbsp=15|vinegar,sirkə,sirke,уксус
black_pepper|Black pepper|🧂|Fats|251|10.4|42|3.3|25.3|||tsp=2.3|black pepper,pepper,istiot,karabiber
cinnamon|Cinnamon|🧂|Fats|247|4|55|1.2|53|||tsp=2.6|cinnamon,darçın,tarçın,корица
cocoa_powder|Cocoa powder|🍫|Sweets|228|19.6|14|13.7|33|||tbsp=5;tsp=2|cocoa,cocoa powder,kakao
corn_starch|Corn starch|🌽|Grains|381|0.3|91|0.1|0.9|||tbsp=8|corn starch,cornstarch,nişasta
maple_syrup|Maple syrup|🍯|Sweets|260|0|67|0.1|0|||tbsp=20;tsp=7|maple syrup,syrup
coconut_milk|Coconut milk, canned|🥥|Drinks|197|2|2.8|21|0||L|cup=240;tbsp=15|coconut milk
turkish_delight|Turkish delight (lokum)|🍬|Sweets|320|0.5|79|0.5|0|15||piece=15|turkish delight,lokum,lokum,рахат-лукум
halva_tahini|Halva (tahini)|🍬|Sweets|520|12|50|30|4|||slice=30;serving=40|halva,halvah,halva,xəlvə,helva,халва
tea_sugar|Tea with sugar (about 1 cube per glass)|🍵|Drinks|20|0|5|0|0||L|armudu glass=100;glass=250|tea with sugar,sweet tea,çay,şəkərli çay,şekerli çay,çay şəkərlə,чай с сахаром
tea_2cubes|Tea with 2 sugar cubes|🍵|Drinks|40|0|10|0|0||L|armudu glass=100|tea 2 sugar,çay 2 qənd,2 şəkərli çay
kompot|Fruit compote (kompot)|🧃|Drinks|40|0.2|10|0|0.2||L|glass=250|kompot,compote,komposto,компот
kvass|Kvass|🥤|Drinks|27|0.2|5.2|0|0||L|glass=250|kvass,kvas,квас
qatiq|Qatıq (sour yogurt)|🥣|Dairy|60|3.3|4.5|3.2|0|||glass=250;bowl=200;tbsp=20|qatiq,qatıq,katik,sour yogurt,катык
suzme|Süzmə (strained yogurt / labneh)|🫙|Dairy|152|6|4|12.5|0|||tbsp=20;serving=60|suzme,süzmə,labneh,labne,strained yogurt,сюзьма
lor_cheese|Lor (curd cheese)|🧀|Dairy|88|11|3|3.5|0|||serving=60;tbsp=20|lor,lor cheese,curd cheese,lor pendiri,лор
brynza|Brynza (brined cheese)|🧀|Dairy|263|17|1.5|21|0|||slice=30;serving=50|brynza,brinza,motal,motal cheese,bryndza,брынза,motal pendiri
kashar|Kashar cheese|🧀|Dairy|331|25|1.5|25|0|||slice=25;serving=40|kashar,kasar,kaşar,kasar peyniri,кашкавал
kaymak|Qaymaq (clotted cream)|🫙|Dairy|301|2.5|3|31|0|||tbsp=20;serving=30|qaymaq,kaymak,kaymak,clotted cream,каймак
plov_lamb|Plov with lamb (typical)|🍚|Meals|191|6|26|7|0.6|||serving=300;plate=350;spoon=60|plov,pilaf,pilav,pilov,plov with lamb,plov az,qoyun plov,пловъ,плов
plov_chicken|Plov with chicken (typical)|🍚|Meals|173|8|24|5|0.6|||serving=300;plate=350|chicken plov,toyuq plov,tavuk pilav,плов с курицей
dolma_grape|Dolma, grape leaves with meat (typical)|🥟|Meals|149|7|11|8.5|1.5|35||piece=35;serving=210|dolma,yarpaq dolması,yarpak dolması,sarma,grape leaf dolma,долма
dolma_cabbage|Dolma, cabbage rolls (typical)|🥟|Meals|118|7|9|6|1.4|60||piece=60;serving=240|kələm dolması,kelem dolmasi,cabbage rolls,голубцы,lahana sarması
dolma_eggplant|Dolma, stuffed eggplant/pepper/tomato (typical)|🍆|Meals|128|6|8|8|1.6|90||piece=90;serving=250|badımcan dolması,badimcan dolmasi,bibər dolması,pomidor dolması,stuffed pepper,stuffed eggplant
lula_kebab|Lula kebab|🍢|Meals|257|16|1|21|0|||skewer=100;serving=150|lula,lyulya,lula kebab,lülə kabab,lule kebab,люля-кебаб
tika_kebab|Lamb kebab (tikə), grilled|🍢|Meals|231|24|0|15|0|||skewer=100;serving=150|kebab,tikə kabab,tika kebab,shashlik,şaşlıq,şiş kebap,шашлык,lamb kebab
chicken_kebab|Chicken kebab, grilled|🍢|Meals|184|27|1|8|0|||skewer=100;serving=150|chicken kebab,toyuq kababı,tavuk şiş,шашлык куриный
tabaka|Chicken tabaka (pan-fried)|🍗|Meals|248|24|2|16|0|||serving=200;half=300|tabaka,tabaka chicken,toyuq tabaka,цыплёнок табака
kete|Kətə (layered pastry)|🥧|Meals|381|7|50|17|1.5|100||piece=100;slice=60|kətə,kete,kata,gata,qata,кята
xangal|Xəngəl (dough with qurut and meat)|🍝|Meals|212|9|25|8.5|1|||serving=350;plate=400|xəngəl,xangal,khangal,hangal,хангял
fasali|Fəsəli (layered flatbread)|🫓|Grains|336|6|42|16|1.5|120||piece=120;slice=60|fəsəli,fesali,fəsəl,fesel,фасали
sabzi_qovurma|Sabzı qovurma (lamb with herbs)|🍲|Meals|215|14|5|15.5|1.5|||serving=250;plate=300|sabzı qovurma,sabzi qovurma,qovurma,sebzi qovurma,сабза говурма
chighirtma|Çığırtma (chicken with eggs and tomato)|🍳|Meals|167|13|4|11|1|||serving=250;plate=300|çığırtma,chighirtma,cigirtma,toyuq çığırtma,чыгыртма
kufta_bozbash|Küftə bozbaş (meatball and chickpea soup)|🍲|Meals|105|7|8|5|1.5|||bowl=400;serving=400|küftə bozbaş,kufta bozbash,kufte bozbash,küftə,кюфта бозбаш
lahmacun|Lahmacun|🫓|Meals|240|11|30|8.5|2|150||piece=150|lahmacun,lahmajun,lahmacun pizza,лахмаджун
pide|Pide with meat|🫓|Meals|258|12|30|10|1.5|300||piece=300;slice=100|pide,ətli pide,etli pide,пиде
manti|Mantı (dumplings with yogurt)|🥟|Meals|192|9|22|7.5|1|||serving=300;bowl=300|mantı,manti,манты
borsch|Borscht|🍲|Meals|52|2.5|6|2|1.2|||bowl=350;serving=350|borş,borsch,borscht,borshch,борщ
syrniki|Syrniki (cottage cheese pancakes)|🥞|Meals|221|13|22|9|0.5|50||piece=50;serving=150|sırnik,sirnik,syrniki,сырники
tarragon|Tarragon (tərxun), fresh|🌿|Veg|49|3.4|6.3|1.1|0|||bunch=30;handful=15|tərxun,tarxun,tarragon,эстрагон,тархун
qutab_meat|Qutab with meat|🫓|Meals|225|9|27|9|1.2|80||qutab=80;serving=160|qutab,gutab,kutab,qutab with meat,ətli qutab,кутаб
qutab_greens|Qutab with greens|🫓|Meals|185|6|28|5.5|1.8|80||qutab=80;serving=160|greens qutab,qutab with greens,göyərtili qutab,gutab greens,кутаб с зеленью
dushbara|Düşbərə (small dumplings in broth)|🥟|Meals|116|7|13|4|0.8|||bowl=300;serving=300;dumpling=3|dushbara,düşbərə,dushbere,dumplings soup,дюшбара
piti|Piti (lamb stew in clay pot)|🍲|Meals|148|9|10|8|2|||serving=450;bowl=400|piti,piti,piti soup,пити
kuku|Kükü (herb omelette)|🍳|Meals|146|9|4|10.5|1.5|||serving=150;slice=75|kuku,kükü,herb omelette,kuku sabzi,кюкю
dovga|Dovğa (yogurt herb soup)|🥣|Meals|58|3|6|2.5|0.8|||bowl=350;serving=300|dovga,dovğa,yogurt soup,довга
bozbash|Bozbaş (lamb and chickpea soup)|🍲|Meals|110|7|7|6|1.5|||bowl=400;serving=350|bozbash,bozbaş,lamb soup,бозбаш
eggplant_salad|Eggplant salad (badımcan salatı)|🍆|Meals|87|1.5|8|5.5|3|||serving=120;tbsp=25|eggplant salad,badımcan salatı,badimcan salati,eggplant caviar,баклажанная икра
lavangi_chicken|Lavangi (chicken with walnut stuffing)|🍗|Meals|217|17|8|13|1.2|||serving=200|lavangi,ləvəngi,levengi,chicken lavangi,лавенги
shakarbura|Şəkərbura|🥮|Sweets|428|7|55|20|1.5|40||piece=40|shakarbura,şəkərbura,şekerbura,шекербура
shorgogal|Şor-qoğal|🥐|Sweets|420|8|52|20|1.5|40||piece=40|shorgogal,şor qoğal,shor gogal,шор-гогал
qurabiye|Qurabiyyə (butter cookie)|🍪|Sweets|462|6|60|22|1.2|25||piece=25|qurabiye,qurabiyyə,kurabiye,курабье
pakhlava|Paxlava (Azerbaijani baklava)|🥮|Sweets|430|7|50|23|2|45||piece=45|pakhlava,paxlava,pahlava
lavash|Lavash|🫓|Grains|275|9|57|1.2|2.5|60||piece=60;sheet=100|lavash,lavaş,lavas,лаваш,yuxa
tandir_bread|Tandır bread (çörək)|🍞|Grains|257|8|53|1.5|2.2|||slice=60;piece=150|tandir bread,tandır çörəyi,tendir corek,çörək,corek,тандырный хлеб,bread
simit|Simit|🥯|Grains|289|9|52|5|2.5|120||piece=120|simit,simit,gevrek,бублик
"""
}
