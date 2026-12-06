-- Leader photos supplied by the party (assets/leader_photos), resized into
-- assets/images/leaders/ and bundled with the app.
update public.public_leaders set photo_path = 'assets/images/608722-pinarayi-vijayan.jpg' where name = 'Pinarayi Vijayan';

update public.public_leaders l set photo_path = 'assets/images/leaders/' || m.slug || '.jpg'
from (values
  ('M. Mehaboob','m_mehaboob'),('V. Chenthamarakshan','v_chenthamarakshan'),('V. P. Anil','v_p_anil'),('Adv. Pushpa Das','adv_pushpa_das'),
  ('R. Nasar','r_nasar'),('E. P. Jayarajan','e_p_jayarajan'),('A. Vijayaraghavan','a_vijayaraghavan'),('M. A. Baby','m_a_baby'),
  ('M. Rajagopalan','m_rajagopalan'),('M. Swaraj','m_swaraj'),('M. V. Govindan','m_v_govindan'),('Elamaram Kareem','elamaram_kareem'),
  ('S. Sudevan','s_sudevan'),('K. H. Babujan','k_h_babujan'),('K. K. Ragesh','k_k_ragesh'),('K. Radhakrishnan','k_radhakrishnan'),
  ('K. Rafeeq','k_rafeeq'),('K. N. Balagopal','k_n_balagopal'),('K. K. Shailaja','k_k_shailaja'),('K. V. Abdulkhader','k_v_abdulkhader'),
  ('T. R. Raghunathan','t_r_raghunathan'),('T. K. Vasu','t_k_vasu'),('T. M. Thomas Isaac','t_m_thomas_isaac'),('T. P. Ramakrishnan','t_p_ramakrishnan'),
  ('P. Mammikutty','p_mammikutty'),('P. Rajeev','p_rajeev'),('P. K. Biju','p_k_biju'),('Raju Abraham','raju_abraham'),
  ('V. Joy','v_joy'),('V. N. Vasavan','v_n_vasavan'),('C. Ajayakumar','c_ajayakumar'),('C. V. Varghese','c_v_varghese'),
  ('C. S. Sujatha','c_s_sujatha'),('S. Satheesh','s_satheesh')
) as m(name, slug)
where l.name = m.name;
