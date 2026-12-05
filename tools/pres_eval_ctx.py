"""Проверка «советников»: одна и та же расплывчатая просьба при разном состоянии страны.
(текст, состояние страны, что должно получиться: {рычаг: знак}) — в обучении не участвует, состояния заданы вручную."""
BASE = dict(wealth=.5, unemp=.12, infl=.12, debt=.3, recession=0, cycle=.1, approval=.55, unrest=.15, army=.6, elite=.6, legit=.6, press=.5, corruption=.4, order=.55,
            crime=.2, war=0, tension=.2, pandemic=0, le=.65, tfr=.55, prison=.15, panic=.1, tenure=.4, dictator=0, tax_income=0, tax_business=0, sp_mil=0, sp_welfare=0,
            money_print=0, interest_rate=0, sp_health=0, anticorruption=0)


def P(**kw):
    c = dict(BASE)
    c.update(kw)
    return c


CASES = [
    ("сделай что-нибудь с экономикой", P(recession=1, unemp=.6, cycle=-.8), {"money_print": 1, "sp_infra": 1, "interest_rate": -1}),
    ("сделай что-нибудь с экономикой", P(infl=.9, cycle=.6), {"interest_rate": 1, "money_print": -1}),
    ("сделай что-нибудь с экономикой", P(debt=.95), {"tax_enforcement": 1, "money_print": -1}),
    ("займись самой острой проблемой страны", P(crime=.85, order=.1), {"sp_police": 1, "goal_crime": 1}),
    ("займись самой острой проблемой страны", P(pandemic=.9, panic=.6), {"emergency_prep": 1, "sp_health": 1}),
    ("займись самой острой проблемой страны", P(war=.9, tension=.9), {"sp_mil": 1}),
    ("займись самой острой проблемой страны", P(corruption=.95), {"anticorruption": 1, "courts_indep": 1}),
    ("успокой народ", P(unrest=.9, approval=.1), {"sp_welfare": 1, "goal_happy": 1}),
    ("обеспечь безопасность страны", P(crime=.8, order=.2), {"sp_police": 1}),
    ("обеспечь безопасность страны", P(war=.8, tension=.8), {"sp_mil": 1}),
    ("поправь дела в стране", P(le=.1), {"sp_health": 1, "goal_life": 1}),
    ("поправь дела в стране", P(tfr=.05), {"family_policy": 1, "goal_pop": 1}),
]
